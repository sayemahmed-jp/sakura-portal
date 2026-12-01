-- v51 · the website sends a lead to the branch the visitor chose; a referral goes to the referring student's branch
create or replace function public.inquiry_branch() returns trigger language plpgsql security definer set search_path to 'public' as $f$
declare g text := upper(nullif(current_setting('sakura.inquiry_branch', true), ''));
begin
  if new.referred_by is not null then
    new.branch_id := coalesce((select branch_id from public.students where id::text = new.referred_by::text), new.branch_id);
  elsif auth.uid() is not null and not exists (select 1 from public.profiles where id = auth.uid()) then
    new.branch_id := coalesce((select branch_id from public.students where auth_user_id = auth.uid() limit 1), new.branch_id);
  elsif g is not null and exists (select 1 from public.branches where id = g and active) then
    new.branch_id := g;
  end if;
  return new;
end $f$;

create or replace function public.submit_inquiry_at(p_name text, p_phone text, p_interest text, p_note text, p_source text, p_branch text)
returns text language plpgsql security definer set search_path to 'public' as $f$
begin
  perform set_config('sakura.inquiry_branch', upper(btrim(coalesce(p_branch, ''))), true);
  return public.submit_inquiry(p_name, p_phone, p_interest, p_note, p_source);
end $f$;
revoke all on function public.submit_inquiry_at(text, text, text, text, text, text) from public;
grant execute on function public.submit_inquiry_at(text, text, text, text, text, text) to anon, authenticated;

select 'ok';
