-- v50 · branches (শাখা): Narayanganj + Munshiganj to start, more added from the portal
-- Each student, class, expense, cash deposit and lead belongs to one branch. Notices, holidays, homework,
-- exams, class plans and teacher records can belong to one branch or (empty) to all of them.
-- A person with a branch on their profile sees only that branch; directors (no branch) see every branch.

create table if not exists public.branches (
  id text primary key check (id ~ '^[A-Z]{2,4}$'),
  name_bn text not null, name_en text not null default '', name_ja text not null default '',
  kind text not null default 'own' check (kind in ('own', 'partner', 'franchise')),
  address_bn text not null default '', address_en text not null default '', address_ja text not null default '',
  phone text not null default '', email text not null default '', map_url text not null default '',
  fees jsonb, active boolean not null default true, sort int not null default 0,
  created_at timestamptz not null default now()
);
alter table public.branches enable row level security;
drop policy if exists "members read branches" on public.branches;
create policy "members read branches" on public.branches for select to authenticated using (public.is_member());
drop policy if exists "director all branches" on public.branches;
create policy "director all branches" on public.branches for all to authenticated using (public.is_director()) with check (public.is_director());
-- the website lists the open branches
drop policy if exists "public read open branches" on public.branches;
create policy "public read open branches" on public.branches for select to anon using (active);
grant select on public.branches to anon, authenticated;
grant insert, update, delete on public.branches to authenticated;

insert into public.branches (id, name_bn, name_en, name_ja, kind, address_bn, address_en, address_ja, phone, email, sort) values
  ('NG', 'নারায়ণগঞ্জ', 'Narayanganj', 'ナラヤンガンジ', 'own',
   '২৩/১ আল্লামা ইকবাল রোড, ২য় তলা (গলাকাটা মসজিদের বিপরীতে), কলেজ রোড, নারায়ণগঞ্জ',
   '23/1 Allama Iqbal Road, 2nd Floor (opposite Golakata Mosque), College Road, Narayanganj',
   'バングラデシュ・ナラヤンガンジ カレッジロード アッラーマ・イクバル通り23/1 2階',
   '01642-173100, 01406-691621', 'info@sakura.institute', 1),
  ('MG', 'মুন্সীগঞ্জ', 'Munshiganj', 'ムンシガンジ', 'partner', '', '', '', '', 'info@sakura.institute', 2)
on conflict (id) do nothing;

-- who belongs where
alter table public.profiles add column if not exists branch_id text references public.branches(id);
alter table public.staff_invites add column if not exists branch_id text references public.branches(id);

-- branch on the data: one branch each (everything there today is Narayanganj)
do $d$ declare t text; begin
  foreach t in array array['students', 'sessions', 'expenses', 'cash_deposits', 'inquiries', 'notices', 'holidays', 'homework', 'exams', 'class_plans', 'teachers'] loop
    execute format('alter table public.%I add column if not exists branch_id text references public.branches(id)', t);
  end loop;
  foreach t in array array['students', 'sessions', 'expenses', 'cash_deposits', 'inquiries'] loop
    execute format('update public.%I set branch_id = ''NG'' where branch_id is null', t);
  end loop;
  update public.teachers set branch_id = 'NG' where branch_id is null;
end $d$;

create or replace function public.my_branch() returns text language sql stable security definer set search_path to 'public' as $f$
  select branch_id from public.profiles where id = auth.uid() $f$;
create or replace function public.branch_ok(b text) returns boolean language sql stable security definer set search_path to 'public' as $f$
  select b is null or coalesce((select branch_id from public.profiles where id = auth.uid()), b) = b $f$;
create or replace function public.student_branch_ok(sid uuid) returns boolean language sql stable security definer set search_path to 'public' as $f$
  select sid is null or public.branch_ok((select branch_id from public.students where id = sid)) $f$;
create or replace function public.default_branch() returns text language sql stable security definer set search_path to 'public' as $f$
  select coalesce((select branch_id from public.profiles where id = auth.uid()),
                  (select branch_id from public.students where auth_user_id = auth.uid() limit 1), 'NG') $f$;
grant execute on function public.my_branch(), public.branch_ok(text), public.student_branch_ok(uuid), public.default_branch() to authenticated, anon;

-- new records land in the branch of whoever makes them; one-branch tables never stay empty
do $d$ declare t text; begin
  foreach t in array array['students', 'sessions', 'expenses', 'cash_deposits', 'inquiries'] loop
    execute format('alter table public.%I alter column branch_id set default public.default_branch()', t);
    execute format('alter table public.%I alter column branch_id set not null', t);
    execute format('create index if not exists %I on public.%I (branch_id)', t || '_branch_idx', t);
  end loop;
  -- one branch or all of them (empty = all); what is there today stays for everyone
  foreach t in array array['notices', 'holidays', 'homework', 'exams', 'class_plans', 'teachers'] loop
    execute format('alter table public.%I alter column branch_id set default public.my_branch()', t);
  end loop;
end $d$;

-- the wall between branches: a restrictive policy sits on top of every existing rule
do $d$ declare t text; begin
  foreach t in array array['students', 'sessions', 'expenses', 'cash_deposits', 'inquiries', 'notices', 'holidays', 'homework', 'exams', 'class_plans', 'teachers'] loop
    execute format('drop policy if exists "branch wall" on public.%I', t);
    execute format('create policy "branch wall" on public.%I as restrictive for all to authenticated using (public.branch_ok(branch_id)) with check (public.branch_ok(branch_id))', t);
  end loop;
  foreach t in array array['payments', 'attendance', 'documents', 'applications', 'certificates', 'class_feedback', 'doc_requests', 'exam_regs',
                           'exam_results', 'homework_submissions', 'mock_attempts', 'office_questions', 'pay_proofs', 'student_days', 'student_fixed',
                           'student_questions', 'video_views', 'commissions'] loop
    execute format('drop policy if exists "branch wall" on public.%I', t);
    execute format('create policy "branch wall" on public.%I as restrictive for all to authenticated using (public.student_branch_ok(student_id)) with check (public.student_branch_ok(student_id))', t);
  end loop;
end $d$;
-- people of other branches stay out of sight (directors, who have no branch, are seen by all)
drop policy if exists "branch wall" on public.profiles;
create policy "branch wall" on public.profiles as restrictive for select to authenticated using (public.branch_ok(branch_id) or id = auth.uid());
-- only people over every branch change the institute settings or read the activity log
drop policy if exists "branch wall" on public.settings;
create policy "branch wall" on public.settings as restrictive for update to authenticated using (public.my_branch() is null) with check (public.my_branch() is null);
drop policy if exists "branch wall" on public.audit_log;
create policy "branch wall" on public.audit_log as restrictive for select to authenticated using (public.my_branch() is null);

-- a student who sends a friend's name sends it to their own branch
create or replace function public.inquiry_branch() returns trigger language plpgsql security definer set search_path to 'public' as $f$
begin
  if auth.uid() is not null and not exists (select 1 from public.profiles where id = auth.uid()) then
    new.branch_id := coalesce((select branch_id from public.students where auth_user_id = auth.uid() limit 1), new.branch_id);
  end if;
  return new;
end $f$;
drop trigger if exists inquiry_branch on public.inquiries;
create trigger inquiry_branch before insert on public.inquiries for each row execute function public.inquiry_branch();

-- branch partner: runs one branch, money included; cannot touch people, settings or other branches
do $d$ declare c record; begin
  for c in select conrelid::regclass t, conname from pg_constraint
           where conrelid in ('public.profiles'::regclass, 'public.staff_invites'::regclass) and contype = 'c' and pg_get_constraintdef(oid) ilike '%head_teacher%' loop
    execute format('alter table %s drop constraint %I', c.t, c.conname);
    execute format('alter table %s add constraint %I check (role in (''admin'',''deputy'',''partner'',''manager'',''staff'',''head_teacher'',''teacher''))', c.t, c.conname);
  end loop;
end $d$;
create or replace function public.is_admin() returns boolean language sql stable security definer set search_path to 'public' as $f$
  select exists (select 1 from public.profiles where id = auth.uid() and role in ('admin','deputy','partner')); $f$;
create or replace function public.is_staff() returns boolean language sql stable security definer set search_path to 'public' as $f$
  select exists (select 1 from public.profiles where id = auth.uid() and role in ('admin','deputy','partner','manager','staff')); $f$;
create or replace function public.can_admit() returns boolean language sql stable security definer set search_path to 'public' as $f$
  select exists (select 1 from public.profiles where id = auth.uid() and role in ('admin','deputy','partner','manager','staff','teacher','head_teacher')); $f$;
create or replace function public.role_title(p_role text) returns text language sql immutable as $f$
  select case p_role when 'admin' then 'পরিচালক' when 'deputy' then 'উপ-পরিচালক' when 'partner' then 'শাখা পার্টনার' when 'manager' then 'ম্যানেজার'
    when 'head_teacher' then 'প্রধান শিক্ষক' when 'teacher' then 'শিক্ষক' else 'অফিস স্টাফ' end $f$;

-- functions that read across tables: an invite carries its branch; students see their own branch's classes, notices and homework
do $d$
declare fn text; src text; out text;
  patches text[][] := array[
    array['claim_invite',     'insert\s+into\s+public\.profiles\s*\(id,\s*name,\s*role\)\s*values\s*\(uid,\s*inv\.name,\s*inv\.role\)', 'insert into public.profiles (id, name, role, branch_id) values (uid, inv.name, inv.role, inv.branch_id)'],
    array['student_homework', 'from\s+public\.homework\s+h\s+where\s+h\.published\s+and', 'from public.homework h where h.published and (h.branch_id is null or h.branch_id = s.branch_id) and'],
    array['student_routine',  'from\s+public\.holidays\s+h\s+where', 'from public.holidays h where (h.branch_id is null or h.branch_id = s.branch_id) and'],
    array['student_routine',  'from\s+public\.class_plans\s+p\s+where', 'from public.class_plans p where (p.branch_id is null or p.branch_id = s.branch_id) and'],
    array['student_routine',  'from\s+public\.sessions\s+se\s+where', 'from public.sessions se where se.branch_id = s.branch_id and']];
  i int;
begin
  for i in 1 .. array_length(patches, 1) loop
    fn := patches[i][1];
    select pg_get_functiondef(p.oid) into src from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = fn limit 1;
    if src ~ patches[i][3] then continue; end if;   -- already done
    out := regexp_replace(src, patches[i][2], patches[i][3]);
    if out = src then raise exception 'patch % not applied to %', i, fn; end if;
    execute out;
  end loop;
  -- notices: staff of one branch see that branch's notices; students see their own branch's
  select pg_get_functiondef(p.oid) into src from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = 'student_notices';
  if src !~ 'branch_ok' then
    out := regexp_replace(src, 'from\s+public\.notices\s+n\s+where\s+n\.published\s+and', 'from public.notices n where n.published and public.branch_ok(n.branch_id) and');   -- first: staff
    out := regexp_replace(out, '(from\s+public\.notices\s+n\s+where\s+n\.published\s+and)(\s+\(n\.ends_on[^;]*?n\.level)', '\1 (n.branch_id is null or n.branch_id = s.branch_id) and\2');   -- second: student
    if out = src or out !~ 's\.branch_id' then raise exception 'notices patch failed'; end if;
    execute out;
  end if;
end $d$;

-- today's staff and teachers all work in Narayanganj; the two directors stay over every branch
update public.profiles set branch_id = 'NG' where role <> 'admin' and branch_id is null;

select string_agg(id || '=' || name_bn, ', ') from public.branches;
