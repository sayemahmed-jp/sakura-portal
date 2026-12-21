-- v54: tighten a few internal helper functions (Supabase security advisor, December 2026)
--
-- These helpers are only ever called from inside other SECURITY DEFINER functions
-- (student_mock_submit, student_me, student_account …), never by the website directly.
-- Until now anyone holding the public key could call them straight through the API
-- with a random id; they now run only from inside the database.
-- Nothing changes for staff or students.

revoke execute on function public.mock_grade(uuid, text)               from public, anon, authenticated;
revoke execute on function public.mock_review_of(uuid)                 from public, anon, authenticated;
revoke execute on function public.mock_test_for(public.students, uuid) from public, anon, authenticated;
revoke execute on function public.mock_student()                       from public, anon, authenticated;
revoke execute on function public.student_fee_state(uuid)              from public, anon, authenticated;
revoke execute on function public.student_block_reason(public.students) from public, anon, authenticated;
revoke execute on function public.next_staff_no(text)                  from public, anon, authenticated;

-- fixed search path for the small helper functions that did not have one
do $$
declare f record;
begin
  for f in select p.oid::regprocedure as sig from pg_proc p join pg_namespace n on n.oid = p.pronamespace
           where n.nspname = 'public' and p.prokind = 'f'
             and p.proname in ('role_title', 'student_levels', 'mock_section_rank', 'bd_today')
  loop
    execute format('alter function %s set search_path = public, pg_temp', f.sig);
  end loop;
end $$;

select 'SAKURA_V54_OK' as result;
