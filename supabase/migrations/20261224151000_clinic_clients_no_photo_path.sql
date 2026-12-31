-- Uzman danışan listesi: çocuğun profil fotoğrafının dosya yolu uzmana dönmez.
-- Taslak 24 Aralık 2026 (Koordinatör; hukuk_notlari AC; koordinatör isteği aynı gün). Çalıştırması Oguz'da.
-- Neden: uzman fotoğrafı açamıyor (depolama kuralı yalnız aileye ve çocuğun cihazına izin verir), ama clinic_clients()
--   'photo:<aile kimliği>/avatars/<dosya>' yolunu metin olarak döndürüyordu. Fotoğraf seçilmiş çocukta avatar artık null;
--   hazır simge adı değişmeden döner. Moyo Mercek bu sütunu kullanmıyor (clinic-app src/lib/clinic.ts listClients), dönüş
--   tipi aynı. Not: uzman children tablosunu satır kuralıyla okuyabildiği için sütun doğrudan sorguyla hâlâ istenebilir;
--   yol tek başına dosyayı açmaz. Tam kapatma tablo erişiminin RPC'ye taşınmasını ister (ayrı iş).
-- Önkoşul: 20261026300000_review_fixes.sql (canlıda). Tablo ya da tarih sütunu eklemez. Tekrar çalıştırılabilir.

create or replace function public.clinic_clients()
returns table (link_id uuid, clinic_id uuid, family_id uuid, child_id uuid, child_name text, avatar text,
               birthday date, label text, consent_at timestamptz, parents text,
               clinician_id uuid, clinician_name text, assigned uuid[])
language sql stable security definer set search_path = '' as $$
  select l.id, l.clinic_id, l.family_id, l.child_id, c.name,
         case when c.avatar like 'photo:%' then null else c.avatar end, c.birthday,
         coalesce((select x.label from public.clinic_link_labels x where x.link_id = l.id), ''), l.consent_at,
         coalesce((select string_agg(coalesce(nullif(trim(p.name), ''), p.nickname), ', ' order by p.created_at)
                   from public.profiles p where p.family_id = l.family_id), ''),
         l.clinician_id, coalesce(m.name, ''),
         coalesce((select array_agg(a.clinician_id order by a.created_at) from public.clinic_link_access a where a.link_id = l.id), '{}')
  from public.clinic_links l
  join public.children c on c.id = l.child_id
  left join public.clinicians m on m.id = l.clinician_id
  where l.clinic_id = public.my_clinic_id() and l.status = 'active' and public.clinician_access()
    and public.clinic_link_visible(l.id)
  order by l.consent_at desc
$$;
revoke execute on function public.clinic_clients() from public, anon;
grant execute on function public.clinic_clients() to authenticated;
