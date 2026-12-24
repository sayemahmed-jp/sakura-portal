-- v57 · বেতন: office staff alongside teachers, bonus / deduction, "আমার বেতন"
-- Everyone except the directors is paid. Office staff (deputy director, manager, office staff)
-- are kept in the same list as the teachers (table "teachers", kind = 'staff'), so salary
-- payments, monthly dues and salary slips work the same way for both.

alter table public.teachers add column if not exists kind text not null default 'teacher';
alter table public.teachers drop constraint if exists teachers_kind_check;
alter table public.teachers add constraint teachers_kind_check check (kind in ('teacher', 'staff'));
alter table public.teachers add column if not exists designation text not null default '';

-- a salary payment can carry a bonus or a deduction for that month
alter table public.expenses add column if not exists bonus integer not null default 0;
alter table public.expenses add column if not exists deduction integer not null default 0;
-- a salary entry may be only a deduction or a bonus record (amount 0)
alter table public.expenses drop constraint if exists expenses_amount_check;
alter table public.expenses add constraint expenses_amount_check check (amount > 0 or (category = 'salary' and amount = 0 and (bonus > 0 or deduction > 0)));

-- the class-teacher picker for teachers shows only teachers, not office staff
create or replace view public.teacher_list as
  select id, name, levels, active from public.teachers where public.is_member() and kind = 'teacher';

-- "আমার বেতন": each person sees only their own salary (matched by the e-mail of their login)
create or replace function public.my_salary() returns jsonb language plpgsql stable security definer set search_path to 'public' as $f$
declare em text; t public.teachers;
begin
  select lower(email) into em from auth.users where id = auth.uid();
  if em is null then return null; end if;
  select * into t from public.teachers where lower(btrim(email)) = em order by active desc, created_at limit 1;
  if t.id is null then return jsonb_build_object('found', false); end if;
  return jsonb_build_object('found', true,
    'person', jsonb_build_object('name', t.name, 'kind', t.kind, 'designation', t.designation, 'pay_type', t.pay_type, 'rate', t.rate, 'joined_on', t.joined_on, 'active', t.active),
    'pays', coalesce((select jsonb_agg(jsonb_build_object('id', x.id, 'period', x.period, 'spent_on', x.spent_on, 'amount', x.amount, 'bonus', x.bonus, 'deduction', x.deduction, 'method', x.method, 'note', x.note) order by x.spent_on desc)
                      from public.expenses x where x.teacher_id = t.id and x.category = 'salary'), '[]'::jsonb),
    'classes', coalesce((select jsonb_object_agg(m, jsonb_build_object('classes', c, 'hours', h)) from (
                      select left(class_date::text, 7) m, count(*) c, round(sum(coalesce(hours, 0))::numeric, 1) h
                      from public.sessions where teacher_id = t.id and class_date >= (current_date - interval '13 months') group by 1) z), '{}'::jsonb));
end $f$;
revoke all on function public.my_salary() from public, anon;
grant execute on function public.my_salary() to authenticated;

select 'SAKURA_V57_OK' as result;
