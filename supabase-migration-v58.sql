-- v58 · salaries are for the directors only (decision of the director, December 2026)
-- Only role 'admin' (পরিচালক) sees or changes salary rates and salary payments.
-- The deputy director, partners, manager and everyone else see only their own salary
-- on "আমার বেতন" (function my_salary, v57). The class-teacher picker keeps using the
-- teacher_list view (names only).

-- salary list (rates, phone, NID …)
drop policy if exists "admin select teachers" on public.teachers;
create policy "admin select teachers" on public.teachers for select using (public.is_director());
drop policy if exists "admin insert teachers" on public.teachers;
create policy "admin insert teachers" on public.teachers for insert with check (public.is_director());
drop policy if exists "admin update teachers" on public.teachers;
create policy "admin update teachers" on public.teachers for update using (public.is_director()) with check (public.is_director());
drop policy if exists "admin delete teachers" on public.teachers;
create policy "admin delete teachers" on public.teachers for delete using (public.is_director());

-- salary payments inside the expenses table
drop policy if exists "salary only directors" on public.expenses;
create policy "salary only directors" on public.expenses as restrictive for all to authenticated
  using (category is distinct from 'salary' or public.is_director())
  with check (category is distinct from 'salary' or public.is_director());

-- the activity log must not show salary changes to anyone else either
drop policy if exists "salary only directors" on public.audit_log;
create policy "salary only directors" on public.audit_log as restrictive for select to authenticated
  using (public.is_director() or not (table_name = 'teachers'
         or (table_name = 'expenses' and 'salary' in (coalesce(old_data ->> 'category', ''), coalesce(new_data ->> 'category', '')))));

select 'SAKURA_V58_OK' as result;
