-- =====================================================================
-- KVKK dökümüne tamamlama iz kaydı (ÖNERİ, 1 Aralık 2026; 30 Kasım Koordinatör açık işi: data_export_of yeni tabloyu içermiyordu).
--   data_export_of(p_user) ebeveynin dökümüne "adim_gecmisi" bölümünü ekler: ailenin çocuklarının adım durum değişimleri
--   (completion_events: child_id, task_id, day, event, actor, old_status, new_status, decline_reason, at; family_id çıkarılır).
--   completions dökümüyle aynı kapsam (aile geneli). completion_events henüz yoksa bölüm yazılmaz (öteki bölümlerdeki
--   to_regclass kuralı); bu yüzden 20261130100000_completion_events.sql'den önce ya da sonra çalıştırılabilir.
--   Tanım veritabanından okunur, yalnız davranış olayları bölümünün arkasına yeni bölüm eklenir (önceki tanım:
--   migrations/20261120231000_nudge_kvkk.sql); biçim beklenmezse göç durur. Tekrar çalıştırılabilir.
-- Sözleşme: sozlesme/veritabani.md 43 (KVKK satırı), hukuk/46 Ek A. Test: supabase/test/test_kvkk_completion_events.sql.
-- =====================================================================
do $$
declare
  d text;
  anchor text := $a$jsonb_build_object('diger_ebeveynin_davranis_olaylari', v_n));
    end if;$a$;
  addition text := $a$
    -- Tamamlama iz kaydı (20261130100000_completion_events.sql uygulanınca): ailenin çocuklarının adım durum değişimleri
    if to_regclass('public.completion_events') is not null then
      execute $q$select coalesce((select jsonb_agg(to_jsonb(e) - 'family_id' order by e.id)
                                    from public.completion_events e where e.family_id = $1), '[]')$q$
        into v_sec using fam;
      out := out || jsonb_build_object('adim_gecmisi', v_sec);
    end if;$a$;
begin
  d := pg_get_functiondef('public.data_export_of(uuid)'::regprocedure);
  if position('adim_gecmisi' in d) > 0 then return; end if;            -- zaten eklenmiş
  if position(anchor in d) = 0 then
    raise exception 'data_export_of beklenen biçimde değil (davranış olayları bölümü bulunamadı); elle güncellenmeli';
  end if;
  execute replace(d, anchor, anchor || addition);
end $$;
