-- Hazır rutin yazımı: "Anne ya da babana" yerine "Annene ya da babana" (27 Aralık 2026; Moyo penceresinin bulgusu).
-- Yalnız bizim hazır şablonumuz ve konu deneme setindeki örneği değişir; ailelerin kaydettiği rutinlere dokunulmaz. Tekrar çalıştırılabilir.
-- Kaynak: veri/gorev_sablonlari.json (gs_home_003), veri/konu_deneme_seti.json.

update public.task_templates set title = 'Annene ya da babana bugün neye yardım edebileceğini sor'
 where key = 'gs_home_003' and title = 'Anne ya da babana bugün neye yardım edebileceğini sor';

update public.topic_gold g set text = 'Annene ya da babana bugün neye yardım edebileceğini sor'
 where g.text = 'Anne ya da babana bugün neye yardım edebileceğini sor'
   and not exists (select 1 from public.topic_gold o where o.kind = g.kind and o.part = g.part and o.icon = g.icon and o.text = 'Annene ya da babana bugün neye yardım edebileceğini sor');

select public.finite_time_guard_attach();
notify pgrst, 'reload schema';
