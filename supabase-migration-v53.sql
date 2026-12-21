-- v53 · directors' investment ledger (পরিচালকদের বিনিয়োগ) — only role 'admin' (পরিচালক) can see or change it.
-- Deputy, partner, manager, staff and teachers get nothing: not the rows, not the history.
create or replace function public.is_director() returns boolean language sql stable security definer set search_path to 'public' as $f$
  select exists (select 1 from public.profiles where id = auth.uid() and role = 'admin'); $f$;

create table if not exists public.director_investments (
  id uuid primary key default gen_random_uuid(),
  investor_id uuid references public.profiles(id) on delete set null,   -- the director, when they have a portal account
  investor_name text not null,                                         -- always kept, so the record survives account changes
  invested_on date not null default current_date,
  amount numeric(14,2) not null check (amount > 0),                    -- in the currency below
  currency text not null default 'BDT' check (currency in ('BDT','JPY','USD')),
  rate numeric(10,4),                                                  -- BDT per 1 unit when not BDT (e.g. JPY 0.77)
  amount_bdt numeric(14,2) not null check (amount_bdt > 0),
  kind text not null default 'investment' check (kind in ('investment','withdrawal')),   -- money put in, or taken back
  method text,                                                         -- cash, bank, bkash, item (paid for something directly)
  note text,
  created_by uuid default auth.uid(),
  created_at timestamptz not null default now(),
  updated_at timestamptz
);
create index if not exists director_investments_on_idx on public.director_investments(invested_on desc);

create table if not exists public.director_investments_log (
  id bigserial primary key,
  at timestamptz not null default now(),
  by_user uuid default auth.uid(),
  by_name text,
  op text not null,
  row_id uuid,
  old_row jsonb,
  new_row jsonb
);

create or replace function public.director_investments_track() returns trigger language plpgsql security definer set search_path to 'public' as $f$
begin
  if tg_op = 'UPDATE' then new.updated_at := now(); end if;
  insert into public.director_investments_log(op, row_id, old_row, new_row, by_name)
  values (tg_op, coalesce(new.id, old.id), case when tg_op <> 'INSERT' then to_jsonb(old) end, case when tg_op <> 'DELETE' then to_jsonb(new) end,
          (select name from public.profiles where id = auth.uid()));
  return coalesce(new, old);
end $f$;
drop trigger if exists director_investments_track on public.director_investments;
create trigger director_investments_track before insert or update or delete on public.director_investments
  for each row execute function public.director_investments_track();

alter table public.director_investments enable row level security;
alter table public.director_investments_log enable row level security;
drop policy if exists "directors only" on public.director_investments;
create policy "directors only" on public.director_investments for all to authenticated
  using (public.is_director()) with check (public.is_director());
drop policy if exists "directors read history" on public.director_investments_log;
create policy "directors read history" on public.director_investments_log for select to authenticated using (public.is_director());
revoke all on public.director_investments, public.director_investments_log from anon;

select 'SAKURA_V53_OK' as result;
