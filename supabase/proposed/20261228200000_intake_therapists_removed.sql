-- "Çocuk şu uzmanlardan biriyle çalışıyor mu?" sorusu kalkar (Oguz, 28 Aralık 2026: "Hangi uzmanla çalışıyor > önerini uygula").
-- Neden: öneri sistemi bu yanıtı okumuyor (parent-app src/lib/recommendCore.ts), uzmana ve istatistiğe gitmiyor;
-- kullanılmayan çocuk verisini sormak KVKK md. 4/2 ölçülülük ilkesine ters. Yanıtların hepsi deneme hesaplarında.
-- 1) Var olan child_therapists yanıtları silinir.
-- 2) Eski bir uygulama sürümü yine gönderirse satır yazılmaz, hata da verilmez (kaldırılan sağlık sorularıyla aynı yol).
--    Tetikleyici intake_answers_guard'dan önce çalışır (ad sırası); null dönünce satır yazılmaz.
-- Çocuk profilindeki works_with alanı bundan sonra hep boş kalır; işlevlerdeki anahtar listeleri zararsızdır,
-- bir sonraki profil değişikliğinde temizlenir. Tekrar çalıştırılabilir.

create or replace function public.intake_answers_drop_removed() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if (tg_op = 'INSERT' and new.question_key = 'child_therapists')
     or (tg_op = 'UPDATE' and old.question_key = 'child_therapists') then
    return null;
  end if;
  return new;
end $$;
revoke execute on function public.intake_answers_drop_removed() from public, anon, authenticated;

drop trigger if exists intake_answers_drop_removed on public.intake_answers;
create trigger intake_answers_drop_removed before insert or update on public.intake_answers
  for each row execute function public.intake_answers_drop_removed();

delete from public.intake_answers where question_key = 'child_therapists';
