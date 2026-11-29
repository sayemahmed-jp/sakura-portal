-- v48 · Manager role (same access as office staff, shown as "ম্যানেজার")
do $d$ declare c record; begin
  for c in select conrelid::regclass t, conname from pg_constraint
           where conrelid in ('public.profiles'::regclass, 'public.staff_invites'::regclass) and contype = 'c' and pg_get_constraintdef(oid) ilike '%head_teacher%' loop
    execute format('alter table %s drop constraint %I', c.t, c.conname);
    execute format('alter table %s add constraint %I check (role in (''admin'',''deputy'',''manager'',''staff'',''head_teacher'',''teacher''))', c.t, c.conname);
  end loop;
end $d$;

create or replace function public.is_staff() returns boolean language sql stable security definer set search_path to 'public' as $f$
  select exists (select 1 from public.profiles where id = auth.uid() and role in ('admin','deputy','manager','staff')); $f$;

create or replace function public.can_admit() returns boolean language sql stable security definer set search_path to 'public' as $f$
  select exists (select 1 from public.profiles where id = auth.uid() and role in ('admin','deputy','manager','staff','teacher','head_teacher')); $f$;

create or replace function public.role_title(p_role text) returns text language sql immutable as $f$
  select case p_role when 'admin' then 'পরিচালক' when 'deputy' then 'উপ-পরিচালক' when 'manager' then 'ম্যানেজার'
    when 'head_teacher' then 'প্রধান শিক্ষক' when 'teacher' then 'শিক্ষক' else 'অফিস স্টাফ' end $f$;

-- SHOVO AHMED: office staff -> manager
update public.profiles set role = 'manager' where role = 'staff' and name ilike '%SHOVO%';
update public.staff_cards set designation = 'ম্যানেজার'
 where profile_id in (select id from public.profiles where role = 'manager') and coalesce(designation, '') in ('', 'অফিস স্টাফ');

select name || ' = ' || role || ' / ' || coalesce((select designation from public.staff_cards c where c.profile_id = p.id), '-') from public.profiles p order by role;
