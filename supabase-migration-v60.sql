-- v60 · the number a salary is sent to (bKash / Nagad), shown when paying and on the person's page
alter table public.teachers add column if not exists pay_number text not null default '';
select 'SAKURA_V60_OK' as result;
