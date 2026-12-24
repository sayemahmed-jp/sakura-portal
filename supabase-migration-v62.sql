-- v62 · notice board for three audiences: students (all / level / batch), staff (all / teachers / office),
-- or one person (one student, or one staff member).
-- A personal notice to a staff member is seen only by that person, the one who wrote it, and the directors.

alter table public.notices add column if not exists audience text not null default 'students';
alter table public.notices drop constraint if exists notices_audience_check;
alter table public.notices add constraint notices_audience_check check (audience in ('students', 'staff', 'person'));
alter table public.notices add column if not exists staff_group text not null default 'all';     -- all | teachers | office
alter table public.notices add column if not exists target_student uuid references public.students(id) on delete cascade;
alter table public.notices add column if not exists target_profile uuid references public.profiles(id) on delete cascade;
alter table public.notices add column if not exists created_by uuid default auth.uid();

drop policy if exists "personal notices private" on public.notices;
create policy "personal notices private" on public.notices as restrictive for select to authenticated
  using (target_profile is null or target_profile = auth.uid() or created_by = auth.uid() or public.is_director());


-- the student site: notices for students (by level / batch) plus personal notices for this student
create or replace function public.student_notices() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare s public.students; lv text[];
begin
  if public.is_member() then
    return coalesce((select jsonb_agg(jsonb_build_object('id', n.id, 'title', n.title, 'body', n.body, 'level', n.level, 'batch', n.batch, 'pinned', n.pinned,
              'ends_on', n.ends_on, 'author', n.author, 'created_at', n.created_at) order by n.pinned desc, n.created_at desc)
      from public.notices n where n.published and n.audience = 'students' and (n.ends_on is null or n.ends_on >= (now() at time zone 'Asia/Dhaka')::date)), '[]'::jsonb);
  end if;
  select * into s from public.students where auth_user_id = auth.uid();
  if not found or s.status = 'dropped' then return '[]'::jsonb; end if;
  lv := public.student_levels(s.package, s.current_level);
  return coalesce((select jsonb_agg(jsonb_build_object('id', n.id, 'title', n.title, 'body', n.body, 'level', n.level, 'batch', n.batch, 'pinned', n.pinned,
            'personal', n.audience = 'person', 'ends_on', n.ends_on, 'author', n.author, 'created_at', n.created_at) order by n.pinned desc, n.created_at desc)
    from public.notices n
   where n.published and (n.ends_on is null or n.ends_on >= (now() at time zone 'Asia/Dhaka')::date)
     and ((n.audience = 'students' and (n.level = 'all' or n.level = any(lv)) and (n.batch = 'all' or n.batch = s.batch))
          or (n.audience = 'person' and n.target_student = s.id))), '[]'::jsonb);
end $$;
revoke all on function public.student_notices() from public;
grant execute on function public.student_notices() to authenticated;

select 'SAKURA_V62_OK' as result;
