-- v65 · branches share only the name. Every branch keeps its own phone, address, email, WhatsApp,
-- payment numbers (bKash / Nagad / bank) and course fees; nothing falls back to another branch's details.

alter table public.branches add column if not exists whatsapp text not null default '';
alter table public.branches add column if not exists pay_bkash text not null default '';
alter table public.branches add column if not exists pay_nagad text not null default '';
alter table public.branches add column if not exists pay_bank text not null default '';

-- Narayanganj keeps what the institute settings hold today; Uttara starts with a copy of the fees to edit
update public.branches b set
  whatsapp = coalesce(nullif(b.whatsapp, ''), s.data ->> 'whatsapp', ''),
  pay_bkash = coalesce(nullif(b.pay_bkash, ''), s.data ->> 'pay_bkash', ''),
  pay_nagad = coalesce(nullif(b.pay_nagad, ''), s.data ->> 'pay_nagad', ''),
  pay_bank = coalesce(nullif(b.pay_bank, ''), s.data ->> 'pay_bank', ''),
  fees = coalesce(b.fees, s.data -> 'fees')
from public.settings s where s.id = 1 and b.id = 'NG';
update public.branches b set fees = coalesce(b.fees, s.data -> 'fees') from public.settings s where s.id = 1 and b.id = 'UT';

-- the institute settings as one branch sees them: the branch's own details replace the institute's (empty stays empty)
create or replace function public.branch_settings(b text) returns jsonb language sql stable security definer set search_path to 'public' as $f$
  select coalesce((select data from public.settings where id = 1), '{}'::jsonb)
      || coalesce((select jsonb_build_object('phone', br.phone, 'address', br.address_bn, 'address_en', br.address_en, 'address_ja', br.address_ja,
                                             'email', br.email, 'whatsapp', br.whatsapp, 'pay_bkash', br.pay_bkash, 'pay_nagad', br.pay_nagad,
                                             'pay_bank', br.pay_bank, 'branch_id', br.id, 'branch_bn', br.name_bn, 'branch_en', br.name_en)
                          || case when br.fees is not null and br.fees <> '{}'::jsonb then jsonb_build_object('fees', br.fees) else '{}'::jsonb end
                   from public.branches br where br.id = b), '{}'::jsonb) $f$;
-- … and as the signed-in student or staff member's branch sees them
create or replace function public.my_settings() returns jsonb language sql stable security definer set search_path to 'public' as $f$
  select public.branch_settings(coalesce((select branch_id from public.students where auth_user_id = auth.uid() limit 1),
                                         (select branch_id from public.profiles where id = auth.uid()))) $f$;
revoke all on function public.branch_settings(text), public.my_settings() from public, anon;
grant execute on function public.branch_settings(text), public.my_settings() to authenticated;

-- the student site, the parent page and the fee guard read their own branch's details
do $d$
declare fn text; def text; n int := 0;
begin
  foreach fn in array array['student_me', 'student_payproofs', 'student_account', 'student_routine', 'student_japan', 'student_exam_dates',
                            'student_referrals'] loop
    select pg_get_functiondef(p.oid) into def from pg_proc p where p.proname = fn and p.pronamespace = 'public'::regnamespace limit 1;
    if def is not null and def ~ 'select data into st from public\.settings where id = 1' then
      execute regexp_replace(def, 'select data into st from public\.settings where id = 1', 'st := public.my_settings()', 'g'); n := n + 1;
    end if;
  end loop;
  select pg_get_functiondef(p.oid) into def from pg_proc p where p.proname = 'parent_view' and p.pronamespace = 'public'::regnamespace limit 1;
  if def ~ 'select data into st from public\.settings where id = 1' then
    execute regexp_replace(def, 'select data into st from public\.settings where id = 1', 'st := public.branch_settings(s.branch_id)', 'g'); n := n + 1;
  end if;
  select pg_get_functiondef(p.oid) into def from pg_proc p where p.proname = 'guard_student_fees' and p.pronamespace = 'public'::regnamespace limit 1;
  if def ~ 'into list_price from public\.settings where id = 1' then
    def := replace(def, $r$select nullif(data -> 'fees' ->> new.package, '')::integer into list_price from public.settings where id = 1$r$,
                        $r$list_price := nullif(public.branch_settings(new.branch_id) -> 'fees' ->> new.package, '')::integer$r$);
    execute def; n := n + 1;
  end if;
  raise notice 'patched % functions', n;
end $d$;

select 'SAKURA_V65_OK' as result,
  (select count(*) from pg_proc where pronamespace = 'public'::regnamespace and prosrc ~ 'my_settings\(\)|branch_settings\((s|new)\.branch_id\)' and proname <> 'my_settings') as functions_on_branch;
