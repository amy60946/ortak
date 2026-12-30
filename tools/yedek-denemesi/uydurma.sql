-- Deneme verisi: tamamı UYDURMA. Üç aile, bir uzman, not, davranış kaydı, seans, mesaj ve dosya satırı.
insert into auth.users (id, is_anonymous, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000d1', false, 'uzman@ornek.invalid', '{"account":"clinician","clinic_name":"Örnek","name":"Örnek Uzman"}'),
  ('00000000-0000-0000-0000-0000000000a1', false, 'bir@ornek.invalid', '{"nickname":"Bir"}'),
  ('00000000-0000-0000-0000-0000000000a2', false, 'iki@ornek.invalid', '{"nickname":"İki"}'),
  ('00000000-0000-0000-0000-0000000000a3', false, 'uc@ornek.invalid', '{"nickname":"Üç"}');
insert into public.children (id, family_id, name, avatar)
  select ('00000000-0000-0000-0000-00000000c00' || i)::uuid, (select family_id from public.profiles where id = ('00000000-0000-0000-0000-0000000000a' || i)::uuid), 'Çocuk ' || i, 'kedi' from generate_series(1, 3) i;
create table if not exists public.deneme_kod (k text primary key, v text);   -- yalnız bu denemede; yedeğe girmez
grant all on public.deneme_kod to authenticated;
set role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-0000000000d1', false);
insert into public.deneme_kod select 'a' || i, public.clinic_create_invite('family', 'Ö') ->> 'code' from generate_series(1, 2) i;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-0000000000a1', false);
select public.redeem_clinic_invite_children((select v from public.deneme_kod where k = 'a1'), array['00000000-0000-0000-0000-00000000c001'::uuid]);
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-0000000000a2', false);
select public.redeem_clinic_invite_children((select v from public.deneme_kod where k = 'a2'), array['00000000-0000-0000-0000-00000000c002'::uuid]);
reset role;
drop table public.deneme_kod;
insert into storage.objects (bucket_id, name) select 'abc', c.family_id || '/ornek-' || n || '.m4a' from public.children c, generate_series(1, 5) n;
insert into public.abc_events (family_id, child_id, antecedent, behavior, consequence, audio_path)
  select c.family_id, c.id, 'önce', 'davranış', 'sonra', c.family_id || '/ornek-' || n || '.m4a' from public.children c, generate_series(1, 5) n;
insert into public.clinic_notes (clinic_id, link_id, author_id, body)
  select l.clinic_id, l.id, '00000000-0000-0000-0000-0000000000d1', 'uydurma not ' || n from public.clinic_links l, generate_series(1, 4) n;
insert into public.clinic_sessions (clinic_id, clinician_id, link_id, starts_at)
  select l.clinic_id, '00000000-0000-0000-0000-0000000000d1', l.id, now() + n * interval '1 day' from public.clinic_links l, generate_series(1, 3) n;
