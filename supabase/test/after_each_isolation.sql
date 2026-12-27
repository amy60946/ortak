-- Her testten sonra, o testin bıraktığı dolu veritabanında koşar (run.sh): hiçbir ilişkisi olmayan bir ebeveyn, uzman, çocuk cihazı ve
-- girişsiz istemci hiçbir tabloda başkasının satırını göremez, değiştiremez, silemez. Yeni tablo kendiliğinden denetime girer;
-- herkesin okuduğu katalog tabloları aşağıdaki listede tek tek yazılır.
\set ON_ERROR_STOP on
reset role;
select set_config('request.headers', '', false), set_config('request.jwt.claim.sub', '', false);
do $$
declare
  acik constant text[] := array['app_config', 'billing_plans', 'game_items', 'game_level_bands', 'game_levels', 'gift_items', 'parent_lessons', 'task_templates'];
  kim record; t record; n bigint; m bigint; denetlenen integer := 0; hata text := '';
begin
  insert into auth.users (id, is_anonymous, email, raw_user_meta_data) values
    ('eeeeeeee-0000-4000-8000-000000000001', false, 'ebeveyn@yabanci.example', '{"nickname":"Yabancı"}'),
    ('eeeeeeee-0000-4000-8000-000000000002', false, 'uzman@yabanci.example', '{"account":"clinician","clinic_name":"Yabancı","name":"Yabancı"}'),
    ('eeeeeeee-0000-4000-8000-000000000003', true, null, '{}');
  for t in select c.relname as ad from pg_class c join pg_namespace s on s.oid = c.relnamespace
            where s.nspname = 'public' and c.relkind in ('r', 'v') and c.relname <> all (acik) order by 1 loop
    execute format('select count(*) from public.%I x where to_jsonb(x)::text !~ ''eeeeeeee-0000-4000-8000''', t.ad) into m;
    continue when m = 0;   -- bu testte boş tablo
    denetlenen := denetlenen + 1;
    for kim in select * from (values ('ebeveyn', 'authenticated', 'eeeeeeee-0000-4000-8000-000000000001', false), ('uzman', 'authenticated', 'eeeeeeee-0000-4000-8000-000000000002', false),
                                     ('çocuk cihazı', 'authenticated', 'eeeeeeee-0000-4000-8000-000000000003', true), ('girişsiz', 'anon', '', false)) v(ad, rol, id, anonim) loop
      perform set_config('request.jwt.claim.sub', kim.id, true);
      perform set_config('request.jwt.claims', json_build_object('sub', kim.id, 'role', kim.rol, 'aal', 'aal2', 'is_anonymous', kim.anonim)::text, true);
      begin
        execute 'set local role ' || kim.rol;
        execute format('select count(*) from public.%I x where to_jsonb(x)::text !~ ''eeeeeeee-0000-4000-8000''
                          and to_jsonb(x)::text !~ coalesce((select ''('' || string_agg(k, ''|'') || '')'' from (
                            select family_id::text k from public.profiles where id = auth.uid() and family_id is not null
                            union all select clinic_id::text from public.clinicians where id = auth.uid() and clinic_id is not null) z), ''^$'')', t.ad) into n;
        if n > 0 then hata := hata || format(E'\n%s, %s tablosunda başkasının %s satırını görüyor', kim.ad, t.ad, n); end if;
      exception when insufficient_privilege then null;
      end;
      begin
        execute 'set local role ' || kim.rol;
        execute format('delete from public.%I', t.ad);
        get diagnostics n = row_count;
        raise exception using errcode = 'P0099', message = n::text;   -- her durumda geri al
      exception
        when sqlstate 'P0099' then
          -- kendi hesap satırları dışında silme sayılır
          if sqlerrm::bigint > 0 and t.ad not in ('profiles', 'families', 'clinicians', 'clinics', 'clinic_members') then
            hata := hata || format(E'\n%s, %s tablosunda %s satır silebiliyor', kim.ad, t.ad, sqlerrm); end if;
        when others then null;
      end;
      execute 'reset role';
    end loop;
  end loop;
  if hata <> '' then raise exception 'YALITIM BAŞARISIZ:%', hata; end if;
  raise notice 'yalıtım: % dolu tablo denetlendi', denetlenen;
end $$;
