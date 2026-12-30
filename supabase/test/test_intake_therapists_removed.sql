-- "Hangi uzmanla çalışıyor" sorusu kalktı (migrations/20261228200000_intake_therapists_removed.sql)
\set ON_ERROR_STOP on
create schema if not exists tst;
create or replace function tst.check(cond boolean, msg text) returns void language plpgsql as $$
begin
  if not coalesce(cond, false) then raise exception 'TEST BAŞARISIZ: %', msg; end if;
  raise notice 'ok: %', msg;
end $$;
grant usage on schema tst to authenticated;
grant execute on all functions in schema tst to authenticated;

insert into auth.users (id, is_anonymous, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000a1', false, 'anne@example.com', '{"nickname":"Anne"}');
insert into public.children (id, family_id, name, avatar)
  select '00000000-0000-0000-0000-00000000c001', family_id, 'Efe', 'kedi' from public.profiles where id = '00000000-0000-0000-0000-0000000000a1';

select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-0000000000a1', false);
set role authenticated;
insert into public.intake_answers (child_id, question_key, answer) values
  ('00000000-0000-0000-0000-00000000c001', 'child_therapists', '["behavior"]'),
  ('00000000-0000-0000-0000-00000000c001', 'child_routine', '["yes"]');
reset role;
select tst.check((select count(*) from public.intake_answers where question_key = 'child_therapists') = 0, 'uzman sorusu yazılmaz, hata da vermez');
select tst.check((select count(*) from public.intake_answers where question_key = 'child_routine') = 1, 'öteki yanıtlar yazılır');
select tst.check(public.child_intake_profile_of('00000000-0000-0000-0000-00000000c001', true) -> 'works_with' = 'null'::jsonb, 'profilde works_with boş');

-- eski yanıt: öneri yeniden çalıştırılınca silinir
alter table public.intake_answers disable trigger intake_answers_drop_removed;
insert into public.intake_answers (user_id, family_id, child_id, question_key, answer, created_at, updated_at)
  select p.id, p.family_id, '00000000-0000-0000-0000-00000000c001', 'child_therapists', '["psych"]', now(), now()
    from public.profiles p where p.id = '00000000-0000-0000-0000-0000000000a1';
alter table public.intake_answers enable trigger intake_answers_drop_removed;
delete from public.intake_answers where question_key = 'child_therapists';
select tst.check((select count(*) from public.intake_answers where question_key = 'child_therapists') = 0, 'eski yanıtlar silinir');
