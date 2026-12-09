-- =====================================================================
-- Yasal metinlerde işletenin kimliği sunucuda doldurulur (uygulandı 9 Aralık 2026). Tekrar çalıştırılabilir.
--   Kullanıcı kararı 9 Aralık 2026 (Koordinatör 6, seçenek A): TestFlight dış testi için Apple incelemesinden önce
--   Gizlilik Politikası'ndaki yer tutucular dolmalı (sozlesme/hukuk_notlari.md 29). İşletenin adı ve tebligat adresi
--   herkese açık depoya yazılmaz: bu kapalı tabloda tutulur (yalnız SQL Editor), yasal metin kaydedilirken yerine konur.
--   Doldurulanlar: [AD SOYAD], [ADRES], [TARİH] ve [YÜRÜRLÜK TARİHİ] (yürürlük günü). [KEP ADRESİ] ve [MERSİS/VKN]
--   verilmezse geçtikleri satır / ifade metinden çıkar (gerçek kişi işleten; KEP ve MERSİS yok, VKN yayımlanmaz).
--   [SÜRE] yer tutucuları bu dosyanın konusu değil (bildirim süreleri, ayrı karar).
--   Nasıl çalışır: legal_documents.body_tpl yer tutuculu özgün metni tutar, body_md doldurulmuş metni. Taslak satıra
--   yer tutuculu metin yazılınca (yasal tohum ya da legal_identity_set) tetikleyici body_tpl'yi saklar, body_md'yi doldurur.
--   Yayımlanmış satıra dokunulmaz (ispat; legal_documents_guard).
--   Kullanım (SQL Editor, değerleri kendin yaz; sohbete ya da depoya yazılmaz):
--     select public.legal_identity_set('Ad Soyad', 'Tebligat adresi');
-- Önkoşul: migrations/20261027200000_legal.sql.
-- =====================================================================
do $$ begin
  if to_regclass('public.legal_documents') is null then
    raise exception 'Önce 20261027200000_legal.sql çalıştırılmalı';
  end if;
end $$;

-- 1. İşletenin kimliği (tek satır; okuma / yazma yalnız sunucu işlevleriyle)
create table if not exists public.legal_identity (
  id          boolean primary key default true check (id),
  name        text not null check (char_length(btrim(name)) between 2 and 160),
  address     text not null check (char_length(btrim(address)) between 5 and 400),
  kep         text check (kep is null or char_length(btrim(kep)) between 5 and 200),
  mersis_vkn  text check (mersis_vkn is null or char_length(btrim(mersis_vkn)) between 5 and 40),
  effective   date not null default current_date,
  updated_at  timestamptz not null default now()
);
alter table public.legal_identity enable row level security;
revoke all on public.legal_identity from public, anon, authenticated;

alter table public.legal_documents add column if not exists body_tpl text check (body_tpl is null or char_length(body_tpl) <= 300000);

-- 2. Doldurma
create or replace function public.legal_date_tr(p_day date) returns text
language sql immutable set search_path = '' as $$
  select extract(day from p_day)::int || ' '
      || (array['Ocak','Şubat','Mart','Nisan','Mayıs','Haziran','Temmuz','Ağustos','Eylül','Ekim','Kasım','Aralık'])[extract(month from p_day)::int]
      || ' ' || extract(year from p_day)::int
$$;
revoke execute on function public.legal_date_tr(date) from public, anon, authenticated;

create or replace function public.legal_fill(p_body text) returns text
language plpgsql stable security definer set search_path = '' as $$
declare
  i public.legal_identity%rowtype;
  s text := p_body;
  d text;
begin
  select * into i from public.legal_identity where id;
  if not found or s is null then return s; end if;
  d := public.legal_date_tr(i.effective);
  -- KEP yoksa: tablo satırı, ";" ile biten listedeki KEP maddesi, "; KEP: …" ifadesi, kalan satır
  if nullif(btrim(i.kep), '') is null then
    s := regexp_replace(s, '\n\|[^\n]*\[KEP ADRESİ\][^\n]*', '', 'g');
    s := regexp_replace(s, ';\n[^\n]*\[KEP ADRESİ\][^\n]*\.', '.', 'g');
    s := regexp_replace(s, ';? ?KEP: `?\[KEP ADRESİ\]`?', '', 'g');
    s := regexp_replace(s, '\n[^\n]*\[KEP ADRESİ\][^\n]*', '', 'g');
  end if;
  -- MERSİS/VKN yoksa: tablo satırı, "MERSİS/VKN: …" ifadesi, ad / adres listesindeki öğe
  if nullif(btrim(i.mersis_vkn), '') is null then
    s := regexp_replace(s, '\n\|[^\n]*\[MERSİS/VKN\][^\n]*', '', 'g');
    s := regexp_replace(s, '(, )?MERSİS/VKN:? `?\[MERSİS/VKN\]`?(\. )?', '', 'g');
    s := regexp_replace(s, ', `?\[MERSİS/VKN\]`?', '', 'g');
    s := regexp_replace(s, '`?\[MERSİS/VKN\]`?', '', 'g');
  end if;
  s := replace(replace(s, '`[AD SOYAD]`', btrim(i.name)), '[AD SOYAD]', btrim(i.name));
  s := replace(replace(s, '`[ADRES]`', btrim(i.address)), '[ADRES]', btrim(i.address));
  s := replace(replace(s, '`[KEP ADRESİ]`', coalesce(btrim(i.kep), '')), '[KEP ADRESİ]', coalesce(btrim(i.kep), ''));
  s := replace(replace(s, '`[MERSİS/VKN]`', coalesce(btrim(i.mersis_vkn), '')), '[MERSİS/VKN]', coalesce(btrim(i.mersis_vkn), ''));
  s := replace(replace(s, '`[YÜRÜRLÜK TARİHİ]`', d), '[YÜRÜRLÜK TARİHİ]', d);
  s := replace(replace(s, '`[TARİH]`', d), '[TARİH]', d);
  return s;
end $$;
revoke execute on function public.legal_fill(text) from public, anon, authenticated;

-- 3. Tetikleyici: taslağa yer tutuculu metin yazılınca özgünü sakla, doldurulmuşu yaz. Ad sırası legal_documents_guard'dan
--    önce çalışır ("fill" < "guard"); yalnız taslakta çalıştığı için yayımlanmış metin kuralına takılmaz.
create or replace function public.legal_documents_fill() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.status = 'draft' and new.body_md ~ '\[(AD SOYAD|ADRES|KEP ADRESİ|MERSİS/VKN|TARİH|YÜRÜRLÜK TARİHİ)\]' then
    new.body_tpl := new.body_md;
    new.body_md := public.legal_fill(new.body_md);
  end if;
  return new;
end $$;
revoke execute on function public.legal_documents_fill() from public, anon, authenticated;
drop trigger if exists legal_documents_fill on public.legal_documents;
create trigger legal_documents_fill before insert or update of body_md on public.legal_documents
  for each row execute function public.legal_documents_fill();

-- 4. Değerleri gir ya da değiştir (SQL Editor); taslak metinler hemen yeniden doldurulur
create or replace function public.legal_identity_set(p_name text, p_address text, p_effective date default null,
                                                     p_kep text default null, p_mersis_vkn text default null)
returns json language plpgsql security definer set search_path = '' as $$
declare
  n integer;
  left_docs text[];
begin
  if char_length(btrim(coalesce(p_name, ''))) < 2 or char_length(btrim(coalesce(p_address, ''))) < 5 then
    raise exception 'Ad soyad ve adres gerekli';
  end if;
  if p_name ~ '[\[\]`]' or p_address ~ '[\[\]`]' then
    raise exception 'Ad ve adreste köşeli parantez ya da ` olmasın';
  end if;
  insert into public.legal_identity (id, name, address, kep, mersis_vkn, effective, updated_at)
  values (true, btrim(p_name), btrim(p_address), nullif(btrim(p_kep), ''), nullif(btrim(p_mersis_vkn), ''),
          coalesce(p_effective, (select l.effective from public.legal_identity l where l.id), current_date), now())
  on conflict (id) do update
    set name = excluded.name, address = excluded.address, kep = excluded.kep, mersis_vkn = excluded.mersis_vkn,
        effective = excluded.effective, updated_at = now();
  update public.legal_documents
     set body_md = coalesce(body_tpl, body_md)
   where status = 'draft'
     and (body_tpl is not null or body_md ~ '\[(AD SOYAD|ADRES|KEP ADRESİ|MERSİS/VKN|TARİH|YÜRÜRLÜK TARİHİ)\]');
  get diagnostics n = row_count;
  left_docs := array(select d.key || ' ' || d.version from public.legal_documents d
                      where d.status <> 'retired' and d.body_md ~ '\[(AD SOYAD|ADRES|KEP ADRESİ|MERSİS/VKN|TARİH|YÜRÜRLÜK TARİHİ)\]'
                      order by 1);
  return json_build_object('filled_docs', n, 'docs_with_placeholders', left_docs,
                           'effective', (select public.legal_date_tr(l.effective) from public.legal_identity l where l.id));
end $$;
revoke execute on function public.legal_identity_set(text, text, date, text, text) from public, anon, authenticated;

select public.finite_time_guard_attach();
