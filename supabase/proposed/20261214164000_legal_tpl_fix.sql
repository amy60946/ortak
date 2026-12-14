-- =====================================================================
-- Yasal metin şablonu (body_tpl) taslak metinle hep aynı kalır (14 Aralık 2026, hata düzeltmesi).
--   Hata: legal_review_mode(true) yer tutucusu olmayan metnin özgününü de body_tpl'e koyuyordu; legal_documents_fill
--   body_tpl'i yalnız yeni metinde yer tutucu varsa yeniliyordu. Sonra gelen tohum body_md'yi güncelledi ama eski
--   body_tpl kaldı; body_tpl'den geri yazan her işlem (legal_identity_set, legal_review_mode(false),
--   20261214151500_legal_effective_today.sql) metni eski kopyaya döndürdü. 14 Aralık'ta yayımlanan v2'ler bu yüzden
--   13 Aralık metni; düzeltilmiş metin v3 olarak yeni tohumla gelir.
--   Düzeltme: taslağa yeni body_md yazılınca, aynı komut body_tpl'i ayrıca değiştirmiyorsa, yer tutuculu metinde
--   body_tpl = yeni metin, yer tutucusuz metinde body_tpl = null. legal_review_mode(true) body_tpl'i kendisi yazdığı
--   için etkilenmez. Taslaklardaki bayat şablonlar da temizlenir. Tekrar çalıştırılabilir.
-- Önkoşul: migrations/20261209100000_legal_identity.sql.
-- =====================================================================
create or replace function public.legal_documents_fill() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.status <> 'draft' then return new; end if;
  if new.body_md ~ '\[(AD SOYAD|ADRES|KEP ADRESİ|MERSİS/VKN|TARİH|YÜRÜRLÜK TARİHİ)\]' then
    new.body_tpl := new.body_md;
    new.body_md := public.legal_fill(new.body_md);
  elsif tg_op = 'UPDATE' and new.body_md is distinct from old.body_md
        and new.body_tpl is not distinct from old.body_tpl then
    new.body_tpl := null;      -- yeni metin yer tutucusuz: eski şablon geçersiz
  end if;
  return new;
end $$;
revoke execute on function public.legal_documents_fill() from public, anon, authenticated;

-- Bayat şablon: doldurulunca bugünkü metni vermeyen taslak şablonu (inceleme görünümü kapalıyken)
update public.legal_documents set body_tpl = null
 where status = 'draft' and body_tpl is not null
   and not (body_tpl ~ '\[(AD SOYAD|ADRES|KEP ADRESİ|MERSİS/VKN|TARİH|YÜRÜRLÜK TARİHİ)\]')
   and body_tpl is distinct from body_md;

select public.finite_time_guard_attach();
