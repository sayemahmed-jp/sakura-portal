-- v56 · ছুটির আবেদন (staff & teacher leave applications)
-- Anyone with a portal account (teacher, head teacher, staff, manager, deputy, partner, director)
-- applies for leave from the portal. Only the directors (role 'admin') see everyone's applications
-- and approve or refuse them. Each person sees only their own.
-- A director cannot approve their own leave: another director does it.

create table if not exists public.leave_requests (
  id uuid primary key default gen_random_uuid(),
  profile_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  name text,                       -- copied from the profile when applying, so the record survives name changes
  role text,
  branch_id text,
  kind text not null default 'casual' check (kind in ('casual','sick','emergency','annual','other')),
  from_date date not null,
  to_date date not null,
  half_day boolean not null default false,
  days numeric(5,1) not null default 1,
  reason text not null default '',
  cover text not null default '',  -- who takes the classes / work meanwhile
  status text not null default 'pending' check (status in ('pending','approved','rejected','cancelled')),
  decided_by uuid,
  decided_by_name text,
  decided_at timestamptz,
  decision_note text not null default '',
  created_at timestamptz not null default now(),
  updated_at timestamptz,
  check (to_date >= from_date)
);
create index if not exists leave_requests_from_idx on public.leave_requests(from_date desc);
create index if not exists leave_requests_profile_idx on public.leave_requests(profile_id);

-- who may change what (the database enforces it, whatever the website sends)
create or replace function public.leave_requests_guard() returns trigger language plpgsql security definer set search_path to 'public' as $f$
declare me public.profiles; dir boolean := public.is_director();
begin
  select * into me from public.profiles where id = auth.uid();
  if tg_op = 'INSERT' then
    if me.id is null then raise exception 'not_allowed'; end if;
    new.profile_id := me.id; new.name := me.name; new.role := me.role; new.branch_id := me.branch_id;
    new.status := 'pending'; new.decided_by := null; new.decided_by_name := null; new.decided_at := null; new.decision_note := '';
    new.created_at := now();
  else
    -- identity never changes
    new.id := old.id; new.profile_id := old.profile_id; new.name := old.name; new.role := old.role; new.branch_id := old.branch_id; new.created_at := old.created_at;
    if new.status is distinct from old.status and new.status in ('approved','rejected') then
      if not dir then raise exception 'only_directors_decide'; end if;
      if old.profile_id = auth.uid() then raise exception 'not_own_leave'; end if;
      -- a decision changes only the decision
      new.kind := old.kind; new.from_date := old.from_date; new.to_date := old.to_date; new.half_day := old.half_day;
      new.days := old.days; new.reason := old.reason; new.cover := old.cover;
      new.decided_by := me.id; new.decided_by_name := me.name; new.decided_at := now();
    elsif old.profile_id = auth.uid() then
      -- the applicant: may edit or cancel while it is still pending; may cancel an approved leave that has not started
      if not (old.status = 'pending' or (old.status = 'approved' and new.status = 'cancelled' and old.from_date > public.bd_today())) then
        raise exception 'leave_locked';
      end if;
      if new.status not in ('pending','cancelled') then raise exception 'not_allowed'; end if;
      new.decided_by := old.decided_by; new.decided_by_name := old.decided_by_name; new.decided_at := old.decided_at; new.decision_note := old.decision_note;
    elsif dir then
      -- a director re-opening a decision (back to pending) or fixing the note
      new.kind := old.kind; new.from_date := old.from_date; new.to_date := old.to_date; new.half_day := old.half_day;
      new.days := old.days; new.reason := old.reason; new.cover := old.cover;
      if new.status = 'pending' then new.decided_by := null; new.decided_by_name := null; new.decided_at := null; end if;
    else
      raise exception 'not_allowed';
    end if;
    new.updated_at := now();
  end if;
  if new.half_day then new.to_date := new.from_date; new.days := 0.5;
  else new.days := (new.to_date - new.from_date) + 1; end if;
  return new;
end $f$;
drop trigger if exists leave_requests_guard on public.leave_requests;
create trigger leave_requests_guard before insert or update on public.leave_requests
  for each row execute function public.leave_requests_guard();
drop trigger if exists audit_leave_requests on public.leave_requests;
create trigger audit_leave_requests after insert or update or delete on public.leave_requests
  for each row execute function public.audit_trigger();

alter table public.leave_requests enable row level security;
drop policy if exists "own or director read leave" on public.leave_requests;
create policy "own or director read leave" on public.leave_requests for select to authenticated
  using (profile_id = auth.uid() or public.is_director());
drop policy if exists "member apply leave" on public.leave_requests;
create policy "member apply leave" on public.leave_requests for insert to authenticated
  with check (public.is_member());
drop policy if exists "own or director update leave" on public.leave_requests;
create policy "own or director update leave" on public.leave_requests for update to authenticated
  using (profile_id = auth.uid() or public.is_director()) with check (profile_id = auth.uid() or public.is_director());
drop policy if exists "director delete leave" on public.leave_requests;
create policy "director delete leave" on public.leave_requests for delete to authenticated
  using (public.is_director());
revoke all on public.leave_requests from anon;
grant select, insert, update, delete on public.leave_requests to authenticated;

select 'SAKURA_V56_OK' as result;
