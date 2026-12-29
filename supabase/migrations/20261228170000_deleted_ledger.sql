-- =====================================================================
-- Silinenler listesi: yedekten dönülürse yeniden silmek için (ÖNERİ, 28 Aralık 2026). Tekrar çalıştırılabilir.
--   hukuk/42 "İmha kaydı" sözü: silinen hesapların rastgele kimlikleri yedek süresi kadar (30 gün) ayrı listede tutulur. Bugüne kadar yoktu:
--   yedekten dönülseydi o arada hesabını silen ailenin kayıtları geri gelirdi.
--   Listede yalnız rastgele kimlik numarası ve saat var; ad, e-posta, içerik yok. İstemciye kapalı.
--   Kullanım (yalnız SQL Editor; adımlar yerel/yedekten-donme.md):
--     dönmeden önce : select public.deleted_ledger_export();          → çıkan metni kopyala
--     döndükten sonra: select public.deleted_replay('<kopyalanan metin>');
--   Her satırın özgün silme saati de taşınır: yeniden silinen kaydın süreleri (bu liste ve uzmanın 30 gün salt okunur kayıtları,
--   20261228190000_clinic_kept_records.sql) dönüş gününden değil ilk silme anından sayılır.
--   Aile satırı listeye yazılmaz: ebeveyn başka aileye katılınca boş kalan ailesi silinir, dönüşte onu silmek ebeveynin verisini götürürdü.
-- Önkoşul: account_delete_of ve retention_job_log göçleri. Test: test_deleted_ledger.sql.
-- =====================================================================

create table if not exists public.deleted_ledger (
  kind       text not null check (kind in ('account', 'child', 'family', 'clinic')),
  id         uuid not null,
  deleted_at timestamptz not null default now(),
  primary key (kind, id)
);
create index if not exists deleted_ledger_at on public.deleted_ledger (deleted_at);
alter table public.deleted_ledger enable row level security;
revoke all on public.deleted_ledger from public, anon, authenticated;

create or replace function public.deleted_ledger_add()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  insert into public.deleted_ledger (kind, id, deleted_at)
  values (tg_argv[0], old.id, coalesce(nullif(current_setting('leikki.kept_deleted_at', true), '')::timestamptz, now()))
  on conflict (kind, id) do update set deleted_at = excluded.deleted_at;
  return null;
exception when others then
  raise warning 'silinenler listesine yazılamadı: %', sqlerrm;   -- silme hiçbir koşulda durmaz
  begin perform public.retention_job_log('29b_deleted_ledger_hata', 1); exception when others then null; end;   -- iz kalsın: dönüşte bu silme listede yoktur
  return null;
end $$;
revoke execute on function public.deleted_ledger_add() from public, anon, authenticated;
drop trigger if exists deleted_ledger_account on auth.users;
create trigger deleted_ledger_account after delete on auth.users for each row execute function public.deleted_ledger_add('account');
drop trigger if exists deleted_ledger_child on public.children;
create trigger deleted_ledger_child after delete on public.children for each row execute function public.deleted_ledger_add('child');
-- Aile ve klinik satırı yeniden silinmez; yalnız "bu aile / klinik gerçekten silindi" kanıtıdır (deleted_replay buna bakar)
drop trigger if exists deleted_ledger_family on public.families;
create trigger deleted_ledger_family after delete on public.families for each row execute function public.deleted_ledger_add('family');
drop trigger if exists deleted_ledger_clinic on public.clinics;
create trigger deleted_ledger_clinic after delete on public.clinics for each row execute function public.deleted_ledger_add('clinic');

create or replace function public.deleted_ledger_export()
returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object('kind', kind, 'id', id, 'at', deleted_at) order by deleted_at), '[]'::jsonb) from public.deleted_ledger
$$;
revoke execute on function public.deleted_ledger_export() from public, anon, authenticated;

create or replace function public.deleted_replay(p_rows jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  r record;
  a integer := 0;
  c integer := 0;
  kalan integer;
  bak uuid[] := '{}';
begin
  if jsonb_typeof(p_rows) is distinct from 'array' then raise exception 'Liste bekleniyor'; end if;
  if exists (select 1 from jsonb_array_elements(p_rows) x
              where coalesce(x ->> 'kind', '') not in ('account', 'child', 'family', 'clinic') or x ->> 'id' is null or x ->> 'at' is null) then
    raise exception 'Listede türü, kimliği ya da silme saati eksik satır var; hiçbir şey silinmedi';
  end if;
  -- Aynı anda silinen hesap, çocuğundan önce işlenir: uzmana kalan kopyanın nedeni "aile silindi" olarak kalsın
  for r in select x ->> 'kind' as kind, (x ->> 'id')::uuid as id, least((x ->> 'at')::timestamptz, now()) as at
             from jsonb_array_elements(p_rows) x where x ->> 'kind' in ('account', 'child') order by 3, 1, 2 loop
    perform set_config('leikki.kept_deleted_at', r.at::text, true);   -- tetikleyiciler özgün silme saatini buradan okur
    if r.kind = 'account' and exists (select 1 from auth.users where id = r.id) then
      -- Yedekte tek ebeveyn (tek uzman) görünen kişi, yedekten sonra başkası katıldığı için ailesini (kliniğini) silmemiş olabilir.
      -- Aile ya da klinik listede yoksa hesap silinmez, elle bakılsın diye bildirilir: silinmemiş ailenin kayıtları gitmesin.
      if exists (select 1 from public.profiles p where p.id = r.id and p.family_id is not null
                    and not exists (select 1 from public.profiles o where o.family_id = p.family_id and o.id <> p.id)
                    and not exists (select 1 from jsonb_array_elements(p_rows) x where x ->> 'kind' = 'family' and (x ->> 'id')::uuid = p.family_id))
         or exists (select 1 from public.clinic_members m where m.clinician_id = r.id and m.status = 'active'
                    and not exists (select 1 from public.clinic_members o where o.clinic_id = m.clinic_id and o.status = 'active' and o.clinician_id <> m.clinician_id)
                    and not exists (select 1 from jsonb_array_elements(p_rows) x where x ->> 'kind' = 'clinic' and (x ->> 'id')::uuid = m.clinic_id)) then
        bak := bak || r.id;
        continue;
      end if;
      perform public.account_delete_of(r.id);
      a := a + 1;
    elsif r.kind = 'child' then
      delete from public.children where id = r.id;
      if found then c := c + 1; end if;
    end if;
  end loop;
  perform set_config('leikki.kept_deleted_at', '', true);
  select count(*) into kalan from jsonb_array_elements(p_rows) x
   where (x ->> 'kind' = 'account' and exists (select 1 from auth.users u where u.id = (x ->> 'id')::uuid))
      or (x ->> 'kind' = 'child' and exists (select 1 from public.children h where h.id = (x ->> 'id')::uuid));
  return jsonb_build_object('hesap', a, 'cocuk', c, 'kalan', kalan, 'bakilacak', to_jsonb(bak));
end $$;
revoke execute on function public.deleted_replay(jsonb) from public, anon, authenticated;

create or replace function public.deleted_ledger_prune()
returns integer language plpgsql security definer set search_path = '' as $$
declare k integer;
begin
  delete from public.deleted_ledger where deleted_at < now() - interval '29 days';   -- günde bir çalışır: hiçbir satır 30 günü aşmaz
  get diagnostics k = row_count;
  perform public.retention_job_log('29a_deleted_ledger', k);
  return k;
end $$;
revoke execute on function public.deleted_ledger_prune() from public, anon, authenticated;

do $$ begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('deleted-ledger-prune', '57 3 * * *', $c$select public.deleted_ledger_prune()$c$);
  else
    raise notice 'pg_cron yok: deleted_ledger_prune zamanlanmadı';
  end if;
exception when others then
  raise notice 'deleted_ledger_prune zamanlanamadı: %', sqlerrm;
end $$;

select public.finite_time_guard_attach();

select count(*) as listedeki_kayit from public.deleted_ledger;
