-- v49 · business card (名刺): Bangla + Japanese details kept with each person's ID card
alter table public.staff_cards add column if not exists meishi jsonb not null default '{}'::jsonb;

-- everyone can fill in their own business card (names, titles, mobile, email) — nothing else
create or replace function public.my_meishi_update(p_meishi jsonb) returns void language plpgsql security definer set search_path to 'public' as $f$
declare k text; m jsonb := '{}'::jsonb; lim jsonb := '{"name_bn":50,"name_ja":40,"name_en":50,"title_bn":40,"title_ja":30,"title_en":40,"phone":20,"email":60}';
begin
  if auth.uid() is null then raise exception 'login'; end if;
  for k in select jsonb_object_keys(lim) loop
    m := m || jsonb_build_object(k, left(btrim(coalesce(p_meishi ->> k, '')), (lim ->> k)::int));
  end loop;
  update public.staff_cards set meishi = m, updated_at = now() where profile_id = auth.uid();
end $f$;
revoke all on function public.my_meishi_update(jsonb) from public, anon;
grant execute on function public.my_meishi_update(jsonb) to authenticated;

-- first fill (each person can correct it in the portal)
update public.staff_cards c set meishi = v.m::jsonb from (values
  ('AHMED SAYEM',         '{"name_bn":"আহমেদ সায়েম","name_ja":"サエム・アハメド","name_en":"Sayem Ahmed"}'),
  ('MD NAZMUL HASAN',     '{"name_bn":"মোঃ নাজমুল হাসান","name_ja":"ナズムル・ハサン","name_en":"Md Nazmul Hasan"}'),
  ('SHOVO AHMED',         '{"name_bn":"শুভ আহমেদ","name_ja":"ショボ・アハメド","name_en":"Shovo Ahmed"}'),
  ('JASHIM AIMAN JARIN',  '{"name_bn":"জসিম আইমান জারিন","name_ja":"ジャシム・アイマン・ジャリン","name_en":"Jashim Aiman Jarin"}'),
  ('SURAIYA AKTER',       '{"name_bn":"সুরাইয়া আক্তার","name_ja":"スライヤ・アクテル","name_en":"Suraiya Akter"}'),
  ('JUMMAN AHAMED',       '{"name_bn":"জুম্মান আহমেদ","name_ja":"ジュンマン・アハメド","name_en":"Jumman Ahamed"}'),
  ('RIYAJUL ISLAM RIYAZ', '{"name_bn":"রিয়াজুল ইসলাম রিয়াজ","name_ja":"リヤジュル・イスラム・リヤズ","name_en":"Riyajul Islam Riyaz"}')
) as v(n, m), public.profiles p
where p.name = v.n and c.profile_id = p.id and c.meishi = '{}'::jsonb;

select p.name || ' → ' || c.meishi::text from public.staff_cards c join public.profiles p on p.id = c.profile_id;
