-- v61 · bank account a salary can be sent to (bank · account number)
alter table public.teachers add column if not exists bank_account text not null default '';
select 'SAKURA_V61_OK' as result;
