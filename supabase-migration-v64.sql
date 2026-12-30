-- v64 · Uttara (Dhaka) is the main branch (প্রধান শাখা), listed first
alter table public.branches drop constraint if exists branches_kind_check;
alter table public.branches add constraint branches_kind_check check (kind in ('main', 'own', 'partner', 'franchise'));
update public.branches set kind = 'main', sort = 0 where id = 'UT';
select 'SAKURA_V64_OK' as result;
