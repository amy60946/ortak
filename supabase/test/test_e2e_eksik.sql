\set ON_ERROR_STOP on

create schema if not exists tst;
create or replace function tst.as_user(u uuid) returns void language plpgsql as $$
begin perform set_config('request.jwt.claim.sub', coalesce(u::text, ''), false); end $$;
create or replace function tst.check(cond boolean, msg text) returns void language plpgsql as $$
begin
  if not coalesce(cond, false) then raise exception 'TEST BAŞARISIZ: %', msg; end if;
  raise notice 'ok: %', msg;
end $$;
create table if not exists tst.kv (k text primary key, v text);
create or replace function tst.v(key text) returns text language sql stable as $$ select v from tst.kv where k = key $$;
create or replace function tst.id(key text) returns uuid language sql stable as $$ select v::uuid from tst.kv where k = key $$;
create or replace function tst.u(x text) returns uuid language sql immutable as $$ select ('00000000-0000-0000-0000-0000000000' || x)::uuid $$;

-- Yalnız beklenen iş hatasını kabul et. Eksik işlev veya sütun testi geçiremez.
create function tst.fails(stmt text, expected text, msg text) returns void language plpgsql as $$
begin
  begin
    execute stmt;
  exception when others then
    if sqlstate <> expected then raise; end if;
    raise notice 'ok: %', msg;
    return;
  end;
  raise exception 'Hata bekleniyordu: %', msg;
end $$;
create or replace function tst.ws(c uuid) returns void language plpgsql as $$
begin perform set_config('request.headers', case when c is null then '' else json_build_object('x-clinic-id', c)::text end, false); end $$;
grant usage on schema tst to authenticated;
grant all on tst.kv to authenticated;
grant execute on all functions in schema tst to authenticated;

begin;
set local time zone 'Europe/Istanbul';
insert into auth.users(id,is_anonymous,raw_user_meta_data) values
  (tst.u('d1'),false,'{"account":"clinician","clinic_name":"Mavi","name":"Ece","practice":"clinic"}'),
  (tst.u('d2'),false,'{"account":"clinician","clinic_name":"Ada Yıldız","name":"Ada Yıldız","practice":"solo"}'),
  (tst.u('d3'),false,'{"account":"clinician","name":"Bora Kaya","practice":"solo"}');
insert into tst.kv select 'mavi',clinic_id::text from public.clinicians where id=tst.u('d1');
update public.clinics set seat_limit=3 where id=tst.id('mavi');

set local role authenticated;
select tst.as_user(tst.u('d3'));
insert into tst.kv select 'bora',public.clinician_personal_code();
select tst.as_user(tst.u('d2'));
insert into tst.kv select 'ada',public.clinician_personal_code();
select public.clinic_session_create(jsonb_build_object(
  'title','Hazırlık','kind','other','starts_at',current_date + 2 + time '10:00','duration_min',45));

select tst.as_user(tst.u('d1'));
select tst.check(public.clinic_member_request(tst.v('ada'))->>'status'='sent','Ada davet edildi');
insert into tst.kv select 'kabul',id::text from public.clinic_member_requests
  where clinician_id=tst.u('d2') and status='pending';
select tst.as_user(tst.u('d2'));
select tst.check(public.clinic_member_respond(tst.id('kabul'),true)->>'status'='accepted','Ada ekibe katıldı');

-- clinic_busy_elsewhere(timestamptz, timestamptz)
select tst.ws(tst.id('mavi'));
select tst.check(public.my_clinic_id()=tst.id('mavi'),'Ada Mavi alanında');
select tst.check((select count(*)=1 and bool_and(clinician_id=tst.u('d2')
    and starts_at=current_date + 2 + time '10:00' and ends_at=current_date + 2 + time '10:45'
    and clinic='Ada Yıldız')
  from public.clinic_busy_elsewhere(p_from => current_date, p_to => current_date + 62)),
  'Tam 62 günlük aralıkta uzman kendi seansını alan adıyla görür');
select tst.check(not exists(select from public.clinic_busy_elsewhere(
  p_from => current_date, p_to => current_date + 62 + time '00:00:01')),
  '62 günü bir saniye aşan aralık boş döner');
select tst.check(not exists(select from public.clinic_busy_elsewhere(
  p_from => current_date + 2 + time '10:45', p_to => current_date + 3)),
  'Aralık başlangıcında biten seans çakışmaz');

select tst.ws(null);
select tst.as_user(tst.u('d3'));
select tst.check(not exists(select from public.clinic_busy_elsewhere(
  p_from => current_date, p_to => current_date + 3)),'Ekip dışındaki uzman doluluğu göremez');
select tst.as_user(tst.u('d1'));
select tst.check((select count(*)=1 and bool_and(clinician_id=tst.u('d2') and clinic is null)
  from public.clinic_busy_elsewhere(p_from => current_date, p_to => current_date + 3)),
  'Sahip üyenin doluluğunu görür, diğer alanın adı gizli kalır');

-- clinic_member_request_cancel(uuid)
select tst.check(public.clinic_member_request(tst.v('bora'))->>'status'='sent','Bora davet edildi');
insert into tst.kv select 'bekleyen',id::text from public.clinic_member_requests
  where clinician_id=tst.u('d3') and status='pending';
select tst.as_user(tst.u('d2'));
select tst.ws(tst.id('mavi'));
select tst.fails($$select public.clinic_member_request_cancel(p_request => tst.id('bekleyen'))$$,
  '42501','Üye ekip davetini iptal edemez');
select tst.as_user(tst.u('d1'));
select tst.check((select status='pending' and decided_at is null from public.clinic_member_requests
  where id=tst.id('bekleyen')),'Yetkisiz denemeden sonra davet bekliyor');
select public.clinic_member_request_cancel(p_request => tst.id('bekleyen'));
select tst.check((select status='cancelled' and decided_at is not null from public.clinic_member_requests
  where id=tst.id('bekleyen')),'Sahip daveti iptal etti ve karar zamanı kaydedildi');
select public.clinic_member_request_cancel(p_request => tst.id('kabul'));
select tst.check((select status='accepted' from public.clinic_member_requests
  where id=tst.id('kabul')),'Kabul edilmiş davet iptal edilemez');
rollback;
