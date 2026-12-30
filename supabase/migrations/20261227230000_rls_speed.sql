-- Erişim kuralları (RLS) büyük tabloda hızlı çalışsın (27 Aralık 2026 stres denemesi: 6 bin aile, 325 bin tamamlama).
-- Kim neyi görür DEĞİŞMEZ. Eskiden "bu satırı görebilir mi" işlevi her satırda yeniden çalışıyordu; süzgeçsiz tek bir okuma
-- 12 sn işlemci harcıyordu. Şimdi kişinin kendi listesi sorgu başında bir kez çıkarılır, tablo dizinle okunur.
-- Eşitlik denetimi: test/after_each_isolation.sql her testten sonra bütün uzman, ebeveyn ve çocuklar için iki yolu karşılaştırır.
-- Yalnız okuma (USING) ifadeleri değişir; yazma koşulları (WITH CHECK) aynı kalır. Tekrar çalıştırılabilir.

-- Uzmanın bu klinikte gördüğü çocuklar: clinic_sees_child ile aynı kural, tek seferde
create or replace function public.clinic_child_ids() returns uuid[]
language sql stable security definer set search_path = '' as $$
  select coalesce(array_agg(distinct l.child_id), '{}')
    from public.clinic_links l
    join public.clinic_members m on m.clinician_id = auth.uid() and m.clinic_id = l.clinic_id and m.status = 'active'
   where l.status = 'active' and l.clinic_id = (select public.my_clinic_id()) and (select public.clinician_access())
     and (m.role = 'owner' or l.clinician_id = m.clinician_id
          or exists (select 1 from public.clinic_link_access a where a.link_id = l.id and a.clinician_id = m.clinician_id))
     and ((select public.clinic_active((select public.my_clinic_id())))
          or l.family_id in (select public.clinic_open_families((select public.my_clinic_id()))))
$$;
create or replace function public.clinic_task_ids() returns uuid[]
language sql stable security definer set search_path = '' as $$
  select coalesce(array_agg(distinct a.task_id), '{}') from public.task_assignments a where a.child_id = any ((select public.clinic_child_ids())::uuid[])
$$;
-- Çocuk cihazına atanmış rutinler: task_assigned_to_me ile aynı kural
create or replace function public.my_task_ids() returns uuid[]
language sql stable security definer set search_path = '' as $$
  select coalesce(array_agg(distinct a.task_id), '{}') from public.task_assignments a join public.children c on c.id = a.child_id where c.user_id = auth.uid()
$$;
revoke execute on function public.clinic_child_ids(), public.clinic_task_ids(), public.my_task_ids() from public, anon;
grant execute on function public.clinic_child_ids(), public.clinic_task_ids(), public.my_task_ids() to authenticated;

alter policy "tamamlama: bağlı klinik okur" on public.completions using (child_id = any ((select public.clinic_child_ids())::uuid[]));
alter policy "tamamlama: ebeveyn" on public.completions using (family_id = (select public.my_family_id()));
alter policy "tamamlama: çocuk okur" on public.completions using (child_id = (select public.my_child_id()));
alter policy "tamamlama olayı: bağlı klinik okur" on public.completion_events using (child_id = any ((select public.clinic_child_ids())::uuid[]));
alter policy "tamamlama olayı: aile okur" on public.completion_events using (family_id = (select public.my_family_id()));
alter policy "abc: bağlı klinik okur" on public.abc_events using (child_id = any ((select public.clinic_child_ids())::uuid[]));
alter policy "abc: aile" on public.abc_events using (family_id = (select public.my_family_id()));
alter policy "atama: bağlı klinik okur" on public.task_assignments using (child_id = any ((select public.clinic_child_ids())::uuid[]));
alter policy "atama: ebeveyn" on public.task_assignments using (family_id = (select public.my_family_id()));
alter policy "atama: çocuk okur" on public.task_assignments using (child_id = (select public.my_child_id()));
alter policy "görev: bağlı klinik okur" on public.tasks using (id = any ((select public.clinic_task_ids())::uuid[]));
alter policy "görev: ebeveyn" on public.tasks using (family_id = (select public.my_family_id()));
alter policy "görev: çocuk okur" on public.tasks using (id = any ((select public.my_task_ids())::uuid[]));
alter policy "çocuk: bağlı klinik okur" on public.children using (id = any ((select public.clinic_child_ids())::uuid[]));
alter policy "çocuk: ebeveyn" on public.children using (family_id = (select public.my_family_id()));
alter policy "çocuk: kendi kaydı" on public.children using (user_id = (select auth.uid()));
alter policy "mesaj: ebeveyn okur" on public.messages using (family_id = (select public.my_family_id()));
alter policy "mesaj: ebeveyn siler" on public.messages using (family_id = (select public.my_family_id()));
alter policy "mesaj: çocuk okur" on public.messages using (child_id = (select public.my_child_id()));
alter policy "coin: ebeveyn okur" on public.coin_ledger using (family_id = (select public.my_family_id()));
alter policy "coin: çocuk okur" on public.coin_ledger using (child_id = (select public.my_child_id()));
alter policy "taş: ebeveyn okur" on public.sun_stone_ledger using (family_id = (select public.my_family_id()));
alter policy "taş: çocuk okur" on public.sun_stone_ledger using (child_id = (select public.my_child_id()));
alter policy "istek: ebeveyn okur" on public.reward_requests using (family_id = (select public.my_family_id()));
alter policy "istek: çocuk okur" on public.reward_requests using (child_id = (select public.my_child_id()));
alter policy "bildirim: kendi okur" on public.notifications using (user_id = (select auth.uid()));
alter policy "bildirim: kendi okundu" on public.notifications using (user_id = (select auth.uid()));
alter policy "bildirim: kendi siler" on public.notifications using (user_id = (select auth.uid()));

select public.finite_time_guard_attach();
notify pgrst, 'reload schema';
