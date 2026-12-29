-- Pazarlama paylaşımı: Buffer'dan çıkacak gönderilerin taslak ve plan kaydı (sozlesme/paylasim.md "Buffer").
-- Kullanıcı kararı 29 Aralık 2026: Instagram, TikTok ve YouTube Buffer'da. Taslaklar Zernio'da bir hesaba bağlı durmak zorundaydı;
-- artık burada durur. Yalnız `social` işlevi sunucu anahtarıyla okur ve yazar; aile, çocuk ya da uzman verisi içermez.
-- Tekrar çalıştırılabilir.
create table if not exists public.social_posts (
  id          uuid primary key,                         -- paket + sürümden üretilir: aynı sürüm iki kez gönderilirse tek kayıt
  rev         integer not null default 0,               -- her yazmada artar; işlev yalnız okuduğu sürümü değiştirir (aynı anda iki onay olmaz)
  status      text not null default 'draft' check (status in ('draft', 'planning', 'scheduled')),
  post        jsonb not null check (jsonb_typeof(post) = 'object'),
  created_at  timestamptz not null default now()
);
create index if not exists social_posts_created_idx on public.social_posts (created_at desc);
alter table public.social_posts enable row level security;
revoke all on public.social_posts from public, anon, authenticated;
grant select, insert, update, delete on public.social_posts to service_role;

-- Medya kovası: Buffer dosyayı bağlantıdan alır, bu yüzden okuma açık; adlar rastgele. Yükleme ve silme yalnız işlevden (kural yok).
-- Yayımlanmak üzere hazırlanmış pazarlama görselleri; gereksiz dosyalar iki gün sonra silinir.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('social-media', 'social-media', true, 50000000, array['video/mp4', 'video/quicktime', 'image/jpeg', 'image/png'])
on conflict (id) do nothing;

select public.finite_time_guard_attach();
