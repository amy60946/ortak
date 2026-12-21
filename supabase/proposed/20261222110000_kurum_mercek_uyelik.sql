-- Moyo Mercek: ekibin bağlı olduğu kurum paketi (ÖNERİ, 22 Aralık 2026; sözleşme sozlesme/kurumsal.md §3 "Moyo Mercek")
-- Önce: proposed/20261222100000_kurumsal.sql (orgs, org_clinics, kurum_10/25/50/100).
--
-- Kurum paketi billing_apply('manual', …) ile gelir; clinician_me() bunu yalnız plan = 'clinic', seat_limit, period_end
-- olarak gösterir. Kurum paketleri billing_plans'ta etkin değildir (uygulamada listelenmez) ve billing_subscriptions
-- istemciye kapalıdır. Üyelik ekranı paketin adını, kurumun adını ve sözleşme bitişini bu işlevden okur;
-- satın alma düğmesi göstermez. Yalnız seçili çalışma alanının etkin üyesi okur; başka ekip ya da aile hiçbir şey almaz.
-- Fiyat, kontenjan, iletişim ve denetim maddeleri dönmez.

-- access_until: kurumun kendi abonelik satırından (billing_apply('manual', 'org:<kurum>:<klinik>')), clinics.period_end'ten değil:
-- klinikte aynı anda başka bir abonelik (ör. App Store) varsa onun tarihi kuruma yazılmasın (Codex incelemesi, 22 Aralık 2026).
-- ended: aşama 'bitti' ya da sözleşme bitiş günü İstanbul takvimiyle geçmiş (geçiş dönemi); active: kurum aboneliği bugün erişim veriyor
-- (bitişte satır 'canceled' olur ama period_end'e kadar erişim sürer).
-- Bir klinik birden çok kuruma bağlıysa sözleşmesi en geç biten döner.
create or replace function public.clinic_org_plan()
returns json language sql stable security definer set search_path = '' as $$
  select json_build_object(
    'plan_id', oc.plan_id,
    'seat_limit', p.seat_limit,
    'org', o.name,
    'kind', o.kind,
    'stage', o.stage,
    'starts_on', o.starts_on,
    'ends_on', o.ends_on,
    'ended', o.stage = 'bitti' or (o.ends_on is not null and o.ends_on < (now() at time zone 'Europe/Istanbul')::date),
    'active', coalesce(s.status in ('active', 'canceled') and s.period_end > now(), false),
    'access_until', s.period_end)
  from public.org_clinics oc
  join public.orgs o on o.id = oc.org_id
  join public.billing_plans p on p.id = oc.plan_id
  left join public.billing_subscriptions s
    on s.clinic_id = oc.clinic_id and s.source = 'manual' and s.external_id = 'org:' || oc.org_id || ':' || oc.clinic_id
  where oc.clinic_id = public.my_clinic_id()
    and exists (select 1 from public.clinic_members m
                 where m.clinic_id = oc.clinic_id and m.clinician_id = auth.uid() and m.status = 'active')
  order by o.ends_on desc nulls last
  limit 1
$$;
revoke execute on function public.clinic_org_plan() from public, anon;
grant execute on function public.clinic_org_plan() to authenticated;
