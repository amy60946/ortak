#!/usr/bin/env python3
"""Konu sınıflamasının veri dosyasını üretir: veri/konu_kurallari.json + veri/konu_deneme_seti.json -> SQL.

Kullanım: python3 tools/konu_sql.py supabase/proposed/<dosya>.sql
Kural değişince yeni sürüm (no) eklenir; yayındaki sürümün satırı değiştirilmez. "check" yarısı kural yazarken okunmaz.
"""
import json
import sys
from pathlib import Path

KOK = Path(__file__).resolve().parent.parent
q = lambda s: "'" + str(s).replace("'", "''") + "'"
kural = json.loads((KOK / 'veri/konu_kurallari.json').read_text())
seti = json.loads((KOK / 'veri/konu_deneme_seti.json').read_text())

o = ["""-- =====================================================================
-- Konu sınıflamasının kural sürümleri ve deneme seti. ÜRETİLEN DOSYA: python3 tools/konu_sql.py
-- Kaynak: veri/konu_kurallari.json, veri/konu_deneme_seti.json. Deneme setindeki bütün metinler bizim yazdığımız örneklerdir;
-- hiçbir ailenin yazısı yoktur. Önce 20261225180000_topic_versions.sql. Tekrar çalıştırılabilir.
-- =====================================================================
insert into public.topic_gold (kind, part, text, icon, topic) values
"""]
o.append(',\n'.join(f"  ({q(r['kind'])}, {q(r['part'])}, {q(r['text'])}, {q(r.get('icon', ''))}, {q(r['topic'])})" for r in seti['rows']))
o.append("\non conflict (kind, part, text, icon) do update set topic = excluded.topic;\n")
for v in kural['versions']:
    kurallar = ',\n   '.join(json.dumps(r, ensure_ascii=False) for r in v['rules'])
    simge = {i: t for t, ss in v.get('icons', {}).items() for i in reversed(ss.split())}
    sozluk = f"(select coalesce(jsonb_object_agg(public.topic_plain(g.text), g.topic), '{{}}'::jsonb) from public.topic_gold g where g.kind = {q(v['kind'])} and g.part = 'library')" if v.get('library') else "'{}'::jsonb"
    o.append(f"\ninsert into public.topic_versions (kind, no, title, note, icon_alone, rules, icons, dict) select {q(v['kind'])}, {v['no']}, {q(v['title'])}, {q(v['note'])}, {str(v['icon_alone']).lower()},\n"
             f"  $k$[{kurallar}]$k$::jsonb,\n  {q(json.dumps(simge, ensure_ascii=False))}::jsonb,\n  {sozluk}\non conflict (kind, no) do nothing;\n")
o.append("""
-- İlk kurulumda: 1. sürüm (bugünkü kurallar) yayına alınır, ölçüyü geçen en yeni sürüm yerine geçer. Panelden yapılan seçim bozulmaz.
do $$
declare x text; n integer;
begin
  foreach x in array array['routine', 'behavior'] loop
    if public.topic_active(x) is null then
      if x = 'routine' then perform public.topic_put_active(x, 1, null); end if;
      for n in select v.no from public.topic_versions v where v.kind = x and v.status = 'draft' order by v.no loop
        if public.topic_blocked(x, n) is null then perform public.topic_put_active(x, n, null); end if;
      end loop;
    end if;
  end loop;
end $$;

select public.finite_time_guard_attach();
notify pgrst, 'reload schema';
""")
Path(sys.argv[1]).write_text(''.join(o))
print(sys.argv[1], len(seti['rows']), 'örnek,', len(kural['versions']), 'sürüm')
