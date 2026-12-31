-- UYGULANDI: 28 Aralık 2026 (Oguz, SQL Editor; sonuç: Leikki Destek, true, 0)
-- Destek e-postaları Leikki adıyla (Oguz, 28 Aralık 2026): otomatik "alındı" yanıtının ve hazır yanıtların imzası "Leikki Destek".
-- support işlevi destek@leikki.com.tr'den gönderiyor (28 Aralık'ta yayınlandı); otomatik yanıt vermeme denetimi yeni alan adını da bilir.
-- Gönderilmiş yazışmalara dokunulmaz. Tekrar çalıştırılabilir. Öteki adlar (bildirim, panel) ayrı öneride, geçiş gününde.

create or replace function public.support_ack_body(p_ref text)
returns text language sql immutable set search_path = '' as $$
  select 'Merhaba,' || E'\n\n'
      || 'İletinizi aldık. Talep numaranız: ' || p_ref || '. En kısa sürede bu adresten yanıt vereceğiz.' || E'\n\n'
      || 'Yanıtlarken konu satırındaki numarayı silmeyin; böylece yazışmanız aynı talepte kalır. Lütfen e-postayla şifre ya da '
      || 'kart bilgisi göndermeyin.' || E'\n\n'
      || 'Bu e-posta otomatik gönderildi.' || E'\n\n'
      || 'Leikki Destek'
$$;
revoke execute on function public.support_ack_body(text) from public, anon, authenticated;

create or replace function public.support_own_domain(p_email text)
returns boolean language sql immutable set search_path = '' as $$
  select coalesce(rtrim(lower(btrim(p_email)), '.') ~ '@([a-z0-9-]+\.)*(leikki|moyoapp)\.com\.tr$', false)
$$;
revoke execute on function public.support_own_domain(text) from public, anon, authenticated;

update public.support_canned_replies set body = replace(body, 'Moyo Destek', 'Leikki Destek') where body like '%Moyo Destek%';

-- Beklenen sonuç: imza "Leikki Destek", yeni_adres true, eski_imza 0
select right(public.support_ack_body('DENEME'), 13) as imza,
       public.support_own_domain('destek@leikki.com.tr') as yeni_adres,
       (select count(*) from public.support_canned_replies where body like '%Moyo Destek%') as eski_imza;
