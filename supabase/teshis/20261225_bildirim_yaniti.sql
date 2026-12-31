-- TEŞHİS 2 (yalnız okur, hiçbir şeyi değiştirmez). Son 6 saatte telefona gönderim yanıtları. Ad, e-posta, cihaz anahtarı döndürmez.
select string_agg(satir, E'\n' order by sira) as sonuc from (
  select r.id as sira, 'YANIT ' || to_char(r.created at time zone 'Europe/Istanbul', 'DD HH24:MI:SS') || ' '
         || coalesce(r.status_code::text, '-') || ' ' || coalesce(left(r.content::text, 120), '-')
         || case when r.timed_out then ' zaman-aşımı' else '' end || coalesce(' hata: ' || left(r.error_msg, 80), '') as satir
    from net._http_response r
   where r.created > now() - interval '6 hours'
     and (r.content::text like '%"sent"%' or r.content::text like '%"skipped"%' or r.error_msg is not null or r.status_code >= 400)
   order by r.id desc limit 60
) x;
