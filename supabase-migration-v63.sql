-- v63 · Uttara (Dhaka) branch, and directors who run one branch only.
-- A director with a branch on their profile (role admin + branch_id) runs that branch fully — students, money,
-- staff, salaries, leave, investments — and sees nothing of the other branches. Directors without a branch see all.

insert into public.branches (id, name_bn, name_en, name_ja, kind, address_bn, address_en, address_ja, phone, email, sort, active)
values ('UT', 'উত্তরা (ঢাকা)', 'Uttara (Dhaka)', 'ダッカ・ウッタラ', 'own', '', '', '', '', 'info@sakura.institute', 3, true)
on conflict (id) do nothing;

-- salary records (teachers) always belong to one branch
update public.teachers set branch_id = 'NG' where branch_id is null;
alter table public.teachers alter column branch_id set default public.default_branch();
alter table public.teachers alter column branch_id set not null;

-- directors' investments belong to a branch too
alter table public.director_investments add column if not exists branch_id text references public.branches(id);
update public.director_investments set branch_id = 'NG' where branch_id is null;
alter table public.director_investments alter column branch_id set default public.default_branch();
alter table public.director_investments alter column branch_id set not null;
drop policy if exists "branch wall" on public.director_investments;
create policy "branch wall" on public.director_investments as restrictive for all to authenticated
  using (public.branch_ok(branch_id)) with check (public.branch_ok(branch_id));
drop policy if exists "branch wall" on public.director_investments_log;
create policy "branch wall" on public.director_investments_log as restrictive for select to authenticated
  using (public.my_branch() is null or coalesce(new_row->>'branch_id', old_row->>'branch_id') = public.my_branch());

-- leave applications stay in their branch
drop policy if exists "branch wall" on public.leave_requests;
create policy "branch wall" on public.leave_requests as restrictive for all to authenticated
  using (public.branch_ok(branch_id) or profile_id = auth.uid()) with check (public.branch_ok(branch_id) or profile_id = auth.uid());

-- invitations: a branch director invites people only into their own branch
drop policy if exists "branch wall" on public.staff_invites;
create policy "branch wall" on public.staff_invites as restrictive for all to authenticated
  using (public.my_branch() is null or branch_id = public.my_branch())
  with check (public.my_branch() is null or branch_id = public.my_branch());

-- people: a branch director changes and removes only people of their branch, and can never take anyone (themselves included) out of it
create or replace function public.guard_profile_branch() returns trigger language plpgsql security definer set search_path to 'public' as $f$
declare b text := public.my_branch();
begin
  if auth.uid() is null or b is null then return coalesce(new, old); end if;
  if old.branch_id is distinct from b then raise exception 'অন্য শাখার মানুষ — শুধু সেই শাখার বা প্রধান পরিচালক বদলাতে পারবেন'; end if;
  if tg_op = 'UPDATE' and new.branch_id is distinct from b then raise exception 'শাখা বদলানো যাবে না — প্রধান পরিচালককে বলুন'; end if;
  return coalesce(new, old);
end $f$;
drop trigger if exists guard_profile_branch on public.profiles;
create trigger guard_profile_branch before update or delete on public.profiles for each row execute function public.guard_profile_branch();

-- ID cards: a branch director edits only their branch's cards
create or replace function public.profile_branch(pid uuid) returns text language sql stable security definer set search_path to 'public' as $f$
  select branch_id from public.profiles where id = pid $f$;
revoke all on function public.profile_branch(uuid) from public, anon;
grant execute on function public.profile_branch(uuid) to authenticated;
drop policy if exists "branch wall ins" on public.staff_cards;
drop policy if exists "branch wall upd" on public.staff_cards;
drop policy if exists "branch wall del" on public.staff_cards;
create policy "branch wall ins" on public.staff_cards as restrictive for insert to authenticated
  with check (public.my_branch() is null or profile_id = auth.uid() or public.profile_branch(profile_id) = public.my_branch());
create policy "branch wall upd" on public.staff_cards as restrictive for update to authenticated
  using (public.my_branch() is null or profile_id = auth.uid() or public.profile_branch(profile_id) = public.my_branch());
create policy "branch wall del" on public.staff_cards as restrictive for delete to authenticated
  using (public.my_branch() is null or public.profile_branch(profile_id) = public.my_branch());

-- only directors over every branch open, change or close branches
drop policy if exists "branch wall ins" on public.branches;
drop policy if exists "branch wall upd" on public.branches;
drop policy if exists "branch wall del" on public.branches;
create policy "branch wall ins" on public.branches as restrictive for insert to authenticated with check (public.my_branch() is null);
create policy "branch wall upd" on public.branches as restrictive for update to authenticated using (public.my_branch() is null);
create policy "branch wall del" on public.branches as restrictive for delete to authenticated using (public.my_branch() is null);

-- a personal notice to a staff member: that person, its writer, and the directors over that person's branch
drop policy if exists "personal notices private" on public.notices;
create policy "personal notices private" on public.notices as restrictive for select to authenticated
  using (target_profile is null or target_profile = auth.uid() or created_by = auth.uid()
         or (public.is_director() and (public.my_branch() is null or public.profile_branch(target_profile) = public.my_branch())));

-- the people list (with emails) shows only the director's own branch
create or replace function public.admin_people() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'not_allowed'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', p.id, 'name', p.name, 'role', p.role, 'created_at', p.created_at, 'branch_id', p.branch_id,
                                                       'email', u.email, 'last_sign_in_at', u.last_sign_in_at) order by p.created_at)
                   from public.profiles p left join auth.users u on u.id = p.id
                   where public.my_branch() is null or p.branch_id = public.my_branch() or p.id = auth.uid()), '[]'::jsonb);
end $$;
revoke all on function public.admin_people() from public, anon;
grant execute on function public.admin_people() to authenticated;

select 'SAKURA_V63_OK' as result;
