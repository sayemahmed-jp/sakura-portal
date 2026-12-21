-- v55: fees and money are for the office only (decision of the director, December 2026)
--
-- Who sees money: পরিচালক (admin), উপ-পরিচালক (deputy), শাখা পার্টনার (partner),
-- ম্যানেজার (manager) and অফিস স্টাফ (staff) — public.is_staff().
-- Teachers and the head teacher no longer read payments, online payment proofs,
-- or a student's fee / discount, and can no longer admit or edit students.
-- They read their class list through the student_class view below (no fee columns).

-- class list for teachers: every column except the money ones and the parent link
drop view if exists public.student_class;
create view public.student_class as
  select id, admission_no, admission_date, name_bn, name_en, dob, gender, nid, passport_no, phone, email,
         address_present, address_permanent, education, guardian_name, guardian_relation, guardian_phone,
         package, current_level, batch, start_date, status, japan_stage, target_school, intake, photo_path,
         notes, created_at, japan_info, auth_user_id, portal_blocked, ref_code, branch_id
  from public.students
  where public.is_member() and public.branch_ok(branch_id);
revoke all on public.student_class from public, anon;
grant select on public.student_class to authenticated;

-- students: the full row (with fees) only for the office
drop policy if exists "staff select students" on public.students;
create policy "staff select students" on public.students for select using (public.is_staff());
drop policy if exists "staff insert students" on public.students;
create policy "staff insert students" on public.students for insert with check (public.is_staff());
drop policy if exists "staff update students" on public.students;
create policy "staff update students" on public.students for update using (public.is_staff()) with check (public.is_staff());

-- payments
drop policy if exists "staff select payments" on public.payments;
create policy "staff select payments" on public.payments for select using (public.is_staff());
drop policy if exists "staff insert payments" on public.payments;
create policy "staff insert payments" on public.payments for insert with check (public.is_staff());

-- online payment proofs sent by students
drop policy if exists "member select pay_proofs" on public.pay_proofs;
create policy "member select pay_proofs" on public.pay_proofs for select using (public.is_staff());
drop policy if exists "member update pay_proofs" on public.pay_proofs;
create policy "member update pay_proofs" on public.pay_proofs for update using (public.is_staff()) with check (public.is_staff());
drop policy if exists "member delete pay_proofs" on public.pay_proofs;
create policy "member delete pay_proofs" on public.pay_proofs for delete using (public.is_staff());

-- the payment screenshots themselves (storage bucket "payproof")
drop policy if exists "payproof read" on storage.objects;
create policy "payproof read" on storage.objects for select
  using (bucket_id = 'payproof' and (public.is_staff() or (storage.foldername(name))[1] = public.my_student_id()::text));
drop policy if exists "payproof delete" on storage.objects;
create policy "payproof delete" on storage.objects for delete using (bucket_id = 'payproof' and public.is_staff());

select 'SAKURA_V55_OK' as result;
