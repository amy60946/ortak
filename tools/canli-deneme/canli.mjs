// Node 22 • Yalnız ayrılmış E2E hesapları. Yanıtlarda sırlar olabilir, ham gövdeyi yazdırma.
import { appendFileSync } from 'node:fs'
import { isDeepStrictEqual as same } from 'node:util'

const base = (process.env.SUPABASE_URL || 'https://uhelhxqgpcjemadhsifx.supabase.co').replace(/\/$/, '')
const { SUPABASE_PUBLISHABLE_KEY: key, E2E_PASSWORD: password, GITHUB_STEP_SUMMARY: summary } = process.env
const confirmation = "update auth.users set email_confirmed_at = now() where email like 'e2e-%@moyoapp.com.tr' and email_confirmed_at is null;"
const uuid = () => crypto.randomUUID()
const now = () => new Date().toISOString()
const local = d => new Intl.DateTimeFormat('sv-SE', {timeZone:'Europe/Istanbul'}).format(new Date(d))
const anchor = Date.parse(local(Date.now()) + 'T12:00:00+03:00')
const day = n => local(anchor + n * 86400000)
const today = day(0), sunday = -(new Date(anchor).getUTCDay() || 7)
const name = 'Deneme Çocuk', label = 'E2E Aile', clinicName = 'E2E Klinik'
const P = {app:'Moyo', role:'parent', tag:'ebeveyn1'}, B = {...P, tag:'ebeveyn2'}
const C = {app:'Mercek', role:'clinic', tag:'uzman'}, G = {app:'Oyun', role:'child', tag:'çocuk'}
const parents = [P,B]
const inventory = new Map()
for (const n of 'child_balance claim_clinic_invite client_config clinic_link_history_set clinic_share_child create_guest_pass create_invite_code decide_reward_request deduct_sun_stones delete_account family_accept_invite family_access family_behavior_none family_book_slot family_booking_slots family_care_plan family_clinic_links family_decline_invite family_incident_report family_kept_trainings family_lessons family_offer_respond family_pending_invites family_report family_reports family_session_cancel family_session_change_request family_session_change_withdraw family_session_respond family_sessions family_suggestions_decided family_target_behaviors family_training_log family_training_module_complete family_training_todo_set family_trainings give_reward join_family kvkk_request_create legal_accept legal_documents_for legal_pending mark_messages_read mark_notifications_read my_kvkk_requests my_referrals parent_lesson_finish parent_lesson_open parent_lesson_practice parent_lesson_start parent_notification_prefs parent_notification_prefs_set parent_setup_complete parent_task_done redeem_child_code redeem_guest_pass register_push_token review_completion revoke_clinic_link send_gift set_child_age_band sun_stones_spendable track_events track_session unlink_child_device unregister_push_token'.split(' ')) inventory.set(n, P)
for (const n of 'care_plan_publish care_plan_publish_selected client_config clinic_assign clinic_attention_summary clinic_busy clinic_busy_elsewhere clinic_calendar_feed clinic_calendar_source_save clinic_clients clinic_create_invite clinic_external_event_mark clinic_inherited_records clinic_invite_mark clinic_invite_policy_set clinic_invite_stats clinic_invites_list clinic_invites_sweep clinic_leave clinic_link_parents clinic_member_remove clinic_member_request clinic_member_request_cancel clinic_member_requests_mine clinic_member_respond clinic_plan_status clinic_report_share clinic_reports_sent clinic_room_save clinic_session_create clinic_session_delete clinic_session_family_note clinic_session_record_save clinic_session_request_answer clinic_session_set_status clinic_session_settings clinic_session_settings_save clinic_session_update clinic_set_responsible clinic_set_suggestion_goal clinic_team clinic_training_remind clinic_update_suggestion clinic_workspace_create clinician_me clinician_notification_prefs clinician_notification_prefs_set clinician_personal_code clinician_personal_workspace clinician_survey_me clinician_survey_save clinician_verification_me clinician_verification_start clinician_verification_submit clinician_workspaces delete_account kvkk_request_create legal_accept legal_documents_for legal_pending mark_notifications_read my_kvkk_requests register_push_token revoke_clinic_link track_events track_session unregister_push_token'.split(' ')) inventory.set(n, C)
for (const n of 'cancel_reward_request child_gifts_pending child_me child_messages child_push_settings_me child_record_boost child_send_message child_set_decline_reason child_set_status child_tasks child_weekly_goal claim_child_gift claim_weekly_goal claim_welcome_coins game_save_get game_save_put mark_messages_read mark_notifications_read redeem_child_code register_push_token request_reward spend_coins track_events track_session unregister_push_token'.split(' ')) inventory.set(n, G)
const tried = new Set(), exclusions = new Map(), rows = []
const previous = 'önceki adım kaldı'
let confirmEmail = false, phase = 'Başlangıç'
const ok = x => !x?.error && x?.ok !== false
const list = Array.isArray, empty = x => list(x) && !x.length
const has = fields => x => x != null && Object.entries(fields).every(([k,v]) => same(x[k],v))
const contains = fields => x => list(x) && x.some(has(fields))
const missing = x => x === undefined || (x !== null && typeof x === 'object' && Object.values(x).some(missing))
function record(u, call, expected, result, error='') {
  rows.push([phase+' · '+u.tag, u.app, call, expected, result, error])
}
function skip(u,call,why=previous,expected='Başarılı yanıt') {
  record(u,call,expected,'ATLANDI','atlandı: '+why)
}
class Failure extends Error {}
function errorSummary(data) {
  const code=data?.code ?? data?.error_code ?? data?.error
  const message=data?.message ?? data?.msg ?? data?.reason
  return [typeof code==='string' && /^[a-zA-Z0-9_]{2,40}$/.test(code) ? code : '',
    typeof message==='string' ? message.slice(0,120).replace(/[\r\n|]/g,' ') : ''].filter(Boolean).join(' · ')
}
const matchesHint = (data,hint) => data?.hint===hint || data?.message?.includes?.(hint)
async function step(u,call,expected,fn,check=ok,ready=true) {
  if (!ready) return skip(u,call,previous,expected)
  try {
    const value = await fn()
    if (!check(value)) {
      const summary=errorSummary(value)
      throw new Failure(summary ? 'Beklenmeyen yanıt · '+summary : 'Beklenen değer bulunamadı')
    }
    record(u,call,expected,'GEÇTİ')
    return value
  } catch (e) {
    record(u,call,expected,'KALDI', e instanceof Failure ? e.message :
      e.name === 'TimeoutError' ? 'Zaman aşımı' : 'İstek veya yanıt işlenemedi')
  }
}
async function http(u,path,method='GET',body,allowed=[],representation=false) {
  const headers = {apikey:key,'Content-Type':'application/json'}
  if (u) {
    if (!u.token) throw new Failure('Oturum yok')
    headers.Authorization = 'Bearer '+u.token
    if (u === C && C.cid) headers['x-clinic-id'] = C.cid
  }
  if (representation) headers.Prefer = 'return=representation'
  const res = await fetch(base+path,{headers,method,body:JSON.stringify(body),redirect:'error',signal:AbortSignal.timeout(12000)})
  const raw = await res.text()
  let data = null
  if (raw) {
    try { data = JSON.parse(raw) } catch { if (res.ok) throw new Failure('JSON bekleniyordu') }
  }
  if (!res.ok) {
    const code = data?.error_code || data?.code || String(res.status)
    if (typeof allowed==='function') {
      if (allowed(data,res.status)) return {denied:code}
    } else if (allowed.includes(code)) return {denied:code}
    throw new Failure(['HTTP '+res.status,errorSummary(data)].filter(Boolean).join(' · '))
  }
  if (typeof allowed==='function') throw new Failure('Beklenmeyen başarı · HTTP '+res.status)
  return data
}
function rpc(u,n,args={},expected='RPC başarılı',check=ok,ready=true,denied=[]) {
  if (arguments.length>=6 && arguments[5]===undefined) ready=false
  return step(u,n,expected,()=>{
    tried.add(n)
    return http(u,'/rest/v1/rpc/'+n,'POST',args,denied)
  },check,!!u.token && !!ready && !missing(args))
}
function read(u,t,q='',expected='Satır listesi',check=list,ready=true) {
  if (arguments.length>=6 && arguments[5]===undefined) ready=false
  return step(u,'GET '+t,expected,()=>http(u,'/rest/v1/'+t+'?'+q),check,
    !!u.token && !!ready && !q.includes('undefined'))
}
const write = (u,t,data,method='POST',q='',count=1) =>
  step(u,method+' '+t,count+' satır',()=>http(u,'/rest/v1/'+t+(q?'?'+q:''),method,data,[],true),
    x=>list(x)&&x.length===count,!!u.token && (method==='DELETE'||!missing(data)) && !q.includes('undefined'))
const edge = (n,q='',check=ok,allowed=[]) => step(C,'GET '+n,allowed.length?'HTTP '+allowed[0]:'Geçerli JSON',
  ()=>http(null,'/functions/v1/'+n+q,'GET',undefined,allowed),check,!q.includes('undefined'))

async function login(u) {
  const email = 'e2e-'+u.tag+'@moyoapp.com.tr'
  const data = u===C ? {account:'clinician',name:'Deneme Uzman',title:'Uzman',clinic_name:clinicName,practice:'clinic'}
    : {name:u===P?'Deneme Bir':'Deneme İki'}
  const valid = x => x?.access_token && x.user?.id && x.user.email===email
  let s = await step(u,'POST token?grant_type=password','Oturum veya kayıt gereksinimi',
    ()=>http(null,'/auth/v1/token?grant_type=password','POST',{email,password},['invalid_credentials','email_not_confirmed']),
    x=>valid(x)||x?.denied)
  if (s?.denied==='invalid_credentials') {
    s = await step(u,'POST signup','E-posta oturumu',async()=>{
      const result = await http(null,'/auth/v1/signup','POST',{email,password,data})
      if (!result?.access_token) { confirmEmail=true; throw new Failure('E-posta onayı gerekli') }
      return result
    },valid)
  } else if (s?.denied==='email_not_confirmed') {
    confirmEmail=true
    record(u,'Auth','Onaylı e-posta','KALDI','E-posta onayı gerekli')
  }
  if (s?.access_token) Object.assign(u,{token:s.access_token,id:s.user.id})
}

// Son bildirim kimliğini her alıcının kendi oturumunda izle. Önceki koşu eşleşemez.
async function baseline(u) {
  const data = await read(u,'notifications','select=id&order=id.desc&limit=1')
  if (data) u.last=data[0]?.id ?? 0
}
async function event(result,kind,to=parents,payload={}) {
  const found = new Map()
  for (const u of to) {
    const data = await read(u,'notifications','user_id=eq.'+u.id+'&kind=eq.'+kind+'&id=gt.'+u.last+'&order=id.desc',
      kind+' · yeni, tek, okunmamış',x=>x.length===1 && has({user_id:u.id,app:u.role,read_at:null})(x[0])
        && has(payload)(x[0].data??{}),result!==undefined && !missing(payload))
    if (data) { u.last=data[0].id; found.set(u,u.last) }
  }
  return found
}
async function state(ids,kind,readBy=parents,ready=true) {
  for (const [u,id] of ids) {
    const seen = readBy.includes(u)
    await read(u,'notifications','id=eq.'+id,kind+(seen?' okundu':' okunmadı'),
      x=>x.length===1 && x[0].kind===kind && !!x[0].read_at===seen,ready)
  }
}
const remove = (u,t,id) => write(u,t,undefined,'DELETE','id=eq.'+id)
let family, child, link
async function cleanup() {
  const start=rows.length
  const kids=await read(P,'children','family_id=eq.'+family,'Yalnız deneme çocukları',x=>x.every(k=>k.name===name))
  const links=await rpc(P,'family_clinic_links',{},'Deneme kliniği bağlantıları',
    x=>list(x)&&x.every(l=>l.clinic_id===C.cid && kids?.some(k=>k.id===l.child_id)))
  for (const l of links??[]) {
    const revoked=await rpc(P,'revoke_clinic_link',{p_link_id:l.link_id})
    if (C.last!==undefined) await event(revoked,'clinic_revoked',[C],{link_id:l.link_id})
  }
  for (const t of ['tasks','rewards']) {
    const data=await read(P,t,'family_id=eq.'+family,'Yalnız E2E kayıtları',x=>x.every(v=>v.title.startsWith('E2E ')))
    for (const v of data??[]) await remove(P,t,v.id)
    await read(P,t,'family_id=eq.'+family,'Kayıt kalmadı',empty)
  }
  if (links) for (const k of kids??[]) {
    if (k.user_id) await rpc(P,'unlink_child_device',{p_child_id:k.id})
    await remove(P,'children',k.id)
  }
  await read(P,'children','family_id=eq.'+family,'Çocuk kalmadı',empty)
  await rpc(P,'family_clinic_links',{},'Bağlantı kalmadı',empty)
  const invites=await rpc(C,'clinic_invites_list',{p_days:90},'Davet listesi',list)
  for (const i of invites??[]) if (i.label===label && i.token && !i.used_at && !['declined','revoked'].includes(i.status))
    await rpc(C,'clinic_invite_mark',{p_code:i.code,p_channel:null,p_revoke:true})
  return rows.slice(start).every(r=>r[4]==='GEÇTİ')
}

async function common(u) {
  const p_app=u.role
  if (u!==G) {
    u.config=await rpc(u,'client_config',{p_app})
    await rpc(u,'legal_documents_for',{p_app},'Yasal metin listesi',list)
    await rpc(u,'legal_pending',{p_app},'Bekleyen metinler',list)
    await rpc(u,'legal_accept',{p_app,p_docs:[]},'Boş kabul reddedildi',has({denied:'P0001'}),true,['P0001'])
    await rpc(u,'my_kvkk_requests')
    const pref=u===C?'clinician_notification_prefs':'parent_notification_prefs'
    const prefs=await rpc(u,pref,{},'Bildirim tercihleri',x=>typeof x?.tips==='boolean')
    await rpc(u,u===C?'clinician_notification_prefs_set':'parent_notification_prefs_set',
      {p_key:'tips',p_on:prefs?.tips},'Tercih korundu',has({tips:prefs?.tips}))
  }
  const meta={p_app,p_platform:'ios',p_version:'e2e'}
  await rpc(u,'track_session',meta)
  await rpc(u,'track_events',{...meta,p_events:[{event:'e2e_smoke',props:{},at:now(),session_id:uuid()}]},'Bir olay',x=>x===1)
}
async function setup(joined) {
  phase='Aile'
  if (!joined) {
    const temp=await write(P,'children',{id:uuid(),family_id:family,name,avatar:'kedi'})
    if (temp) {
      const id=temp[0].id
      await read(B,'children','id=eq.'+id,'Katılmadan önce çocuk görünmez',empty)
      await rpc(B,'mark_messages_read',{p_child_id:id},'Başka aile postası kapalı',has({denied:'42501'}),true,['42501'])
      await remove(P,'children',id)
    }
    const code=(await rpc(P,'create_invite_code',{p_kind:'parent',p_child_id:null},'Aile kodu',x=>x[0]?.code))?.[0].code
    await rpc(B,'claim_clinic_invite',{p_key:code},'HTTP 400 · invalid_code · not_found',ok,true,
      (data,status)=>status===400 && has({error:'invalid_code',reason:'not_found'})(data))
    const join=await rpc(B,'join_family',{p_code:code},'Aynı aile',has({family_id:family}))
    await event(join,'parent_joined',[P],{profile_id:B.id})
  } else skip(B,'join_family','Önceki koşudan beri aynı ailede, ayrılma RPC’si yok')
  const members=await read(P,'profiles','family_id=eq.'+family,'İki ebeveyn',x=>x.length===2&&parents.every(u=>contains({id:u.id})(x)))
  if (!members) return
  await rpc(P,'family_access')
  await rpc(P,'my_referrals')
  await rpc(P,'parent_setup_complete')
  child=(await write(P,'children',{id:uuid(),family_id:family,name,avatar:'kedi'}))?.[0].id
  await rpc(P,'set_child_age_band',{p_child_id:child,p_band:'A'})
  const code=(await rpc(P,'create_invite_code',{p_kind:'child',p_child_id:child},'Cihaz kodu',x=>x[0]?.code))?.[0].code
  const s=await step(G,'POST signup {}','Anonim oturum',()=>http(null,'/auth/v1/signup','POST',{}),
    x=>x?.access_token&&x.user?.is_anonymous===true,!!code)
  if (s) Object.assign(G,{token:s.access_token,id:s.user.id,last:0})
  const redeemed=await rpc(G,'redeem_child_code',{p_code:code},'Çocuk eşleşti',has({child_id:child}))
  await event(redeemed,'device_linked')
  await read(G,'children','select=id&user_id=eq.'+G.id,'Bağlı çocuk',contains({id:child}),!!redeemed)
  await read(P,'invite_codes','code=eq.'+code,'Kod doğru cihazca kullanıldı',x=>x[0]?.used_at&&x[0].used_by===G.id,!!redeemed)
  if (!redeemed) { G.token=undefined; return }
  await rpc(G,'child_me',{},name,has({name}))
  await rpc(G,'claim_welcome_coins',{},'20 inci',has({coins:20}))
  await common(G)
  const save={version:1,e2e:uuid()}
  const saved=await rpc(G,'game_save_put',{p_data:save})
  await rpc(G,'game_save_get',{},'Aynı kayıt',x=>same(x,save),saved!==undefined)
}
const routine=uuid()
let book, daily
async function task(title,recurring=false,adult=false) {
  const t=(await write(P,'tasks',{id:uuid(),title:'E2E '+title,family_id:family,start_date:day(recurring?-35:0),
    recurring,repeat_kind:'daily',requires_review:!recurring,...(recurring?
      {routine_id:routine,routine_title:'E2E Sabah',routine_icon:'sun',routine_position:0}:{})}))?.[0].id
  const a={task_id:t,family_id:family}
  if (adult) return (await write(P,'parent_assignments',{...a,user_id:P.id,difficulty:'hard'})) && t
  const assigned=await write(P,'task_assignments',{...a,child_id:child,difficulty:'easy',coins:5})
  await event(assigned,'task_assigned',[G],{task_id:t})
  return assigned && t
}
const status=(id,s,expected=s,ready=true)=>rpc(G,'child_set_status',{p_task_id:id,p_date:today,p_status:s},expected,x=>x===expected,ready)
const review=(u,id,s,note,ready,date=today,extra={})=>rpc(u,'review_completion',
  {p_task_id:id,p_child_id:child,p_date:date,p_status:s,p_note:note,...extra},s,ok,ready)
const tasks=(desc,check)=>rpc(G,'child_tasks',{p_from:today,p_to:today},desc,check,book&&daily)
const me=(balance,sun_stones,sun_stones_spendable)=>rpc(G,'child_me',{},balance+' inci, '+sun_stones+' taş, kullanılabilir '+sun_stones_spendable,
  has({balance,sun_stones,sun_stones_spendable}))
async function work() {
  phase='Görev ve rutin'
  book=await task('Kitap oku')
  daily=await task('Diş fırçala',true)
  await tasks('İki görev ve bir otomatik rutin',x=>x.length===2&&x.every(t=>t.status==='assigned')&&contains({routine_id:routine,requires_review:false})(x))
  await rpc(G,'child_record_boost',{p_task_id:book,p_date:today,p_choice:'skipped'})
  const first=await status(book,'pending')
  const pending=await event(first,'task_done',parents,{task_id:book,status:'pending'})
  await read(B,'completions','child_id=eq.'+child+'&status=eq.pending','Yalnız kitap',x=>x.length===1&&x[0].task_id===book,first)
  const undo=await status(book,'assigned','assigned',!!first)
  await event(undo,'task_undone',parents,{undone:'pending'})
  await state(pending,'task_done',parents,!!undo)
  await read(P,'completions','task_id=eq.'+book,'Geri alma kaydı sildi',empty,!!undo)
  const declined=await status(book,'declined')
  const reason=await rpc(G,'child_set_decline_reason',{p_task_id:book,p_date:today,p_reason:'hard'},'Zor geldi',ok,declined)
  const refusal=await event(reason,'task_declined',parents,{reason:'hard'})
  await read(P,'completions','task_id=eq.'+book,'Ret nedeni',contains({status:'declined',decline_reason:'hard'}),reason!==undefined)
  const back=await status(book,'assigned','assigned',!!declined)
  await event(back,'task_undone',parents,{undone:'declined'})
  await state(refusal,'task_declined',parents,!!back)
  const again=await status(book,'pending')
  const done=await event(again,'task_done')
  const retry=await review(P,book,'retry','Son sayfayı da oku',!!again)
  await event(retry,'task_retry',[G])
  await state(done,'task_done',parents,retry!==undefined)
  await tasks('Tekrar notu',contains({task_id:book,status:'retry',parent_note:'Son sayfayı da oku'}))
  const redo=await status(book,'pending','pending',retry!==undefined)
  const notice=await event(redo,'retry_done')
  await rpc(P,'child_balance',{p_child_id:child},'Onaydan önce 20',x=>x===20)
  const approved=await review(P,book,'approved','Harika',!!redo,today,{p_motivation:2,p_stones:1})
  await event(approved,'task_approved',[G])
  await state(notice,'retry_done',parents,approved!==undefined)
  await read(P,'completions','task_id=eq.'+book,'Onay ve değerlendirme',contains({status:'approved',motivation:2,stones:1,reviewed_by:P.id}))
  await me(25,1,1)
  const auto=await status(daily,'pending','approved')
  // Gün özeti adım satırından önce yazılır (migrations/20261226120000_notification_modes.sql); sıra kimliğe göre okunur
  await event(auto,'day_complete',parents,{steps:2,pending:0})
  await event(auto,'task_done',parents,{task_id:daily,status:'approved'})
  await me(30,2,2)
  await tasks('12 XP',x=>x.length===2&&x.every(t=>t.status==='approved'&&t.difficulty==='easy'))
  await rpc(G,'child_set_status',{p_task_id:daily,p_date:today,p_status:'assigned'},'Otomatik onay geri alınamaz',has({denied:'P0001'}),auto,['P0001'])
  const table=await task('Masayı topla')
  const ask=await status(table,'pending')
  const ids=await event(ask,'task_done')
  const no=await review(B,table,'rejected','Yarın birlikte yapalım',!!ask)
  await event(no,'task_rejected',[G])
  await state(ids,'task_done',parents,no!==undefined)
  await read(P,'completions','task_id=eq.'+table,'Reddedildi',contains({status:'rejected'}))
  await rpc(P,'child_balance',{p_child_id:child},'Ret sonrası 30',x=>x===30)
}
let reward
async function rewards() {
  phase='Ödüller'
  reward=(await write(P,'rewards',{id:uuid(),family_id:family,title:'E2E Park',cost:1}))?.[0].id
  await read(G,'rewards','select=id,title,kind,cost,unit,unit_amount,icon&order=cost.asc','Park 1 taş',contains({id:reward,cost:1}),!!reward)
  for (const [index,decision] of ['canceled','rejected','approved'].entries()) {
    const req=await rpc(G,'request_reward',{p_reward_id:reward,p_quantity:1},'Bekleyen talep',x=>x.request_id&&x.status==='pending'&&(index||x.first))
    const id=req?.request_id
    const ids=await event(req,'reward_request',parents,{request_id:id})
    await read(P,'reward_requests','id=eq.'+id,'Bekleyen talep 1 taş',contains({status:'pending',cost:1}))
    if (!index) {
      const cancel=await rpc(G,'cancel_reward_request',{p_request_id:id})
      await event(cancel,'reward_canceled',parents,{request_id:id})
      await state(ids,'reward_request',parents,cancel!==undefined)
    } else {
      const approve=index===2
      const r=await rpc(approve?B:P,'decide_reward_request',{p_request_id:id,p_approve:approve,p_note:approve?null:'Yarın'},
        decision,has({status:decision,balance:approve?1:2}))
      await event(r,'reward_decided',[G],{request_id:id,approved:approve})
      await state(ids,'reward_request',parents,r!==undefined)
    }
    await read(index?G:B,'reward_requests','id=eq.'+id,decision,contains({status:decision,...(index===1?{note:'Yarın'}:{})}))
  }
  await me(30,2,1)
  await rpc(P,'sun_stones_spendable',{p_child_id:child},'1 taş',x=>x===1)
}
async function messages() {
  phase='Posta'
  const sent=await write(P,'messages',{family_id:family,child_id:child,sender:'parent',sender_id:P.id,kind:'text',body:'Hazır mısın?'})
  const mail=await event(sent,'message',[G])
  await rpc(G,'child_messages',{p_limit:100},'Gelen mesaj',contains({body:'Hazır mısın?'}),sent)
  const seen=await rpc(G,'mark_messages_read',{},'Bir mesaj',x=>x===1,sent)
  await state(mail,'message',[G],!!seen)
  const reply=await rpc(G,'child_send_message',{p_kind:'text',p_body:'Hazırım'},'Yanıt kimliği',x=>x.id)
  const inbox=await event(reply,'message')
  await read(P,'messages','id=eq.'+reply?.id,'Okunmamış yanıt',contains({sender:'child',body:'Hazırım',read_at:null}))
  const opened=await rpc(P,'mark_messages_read',{p_child_id:child},'Bir mesaj',x=>x===1,reply)
  await state(inbox,'message',[P],!!opened)
  await rpc(P,'mark_notifications_read',{p_ids:[inbox.get(P)]},'Zaten okundu',x=>x===0,opened)
  await read(P,'messages','child_id=eq.'+child,'İki mesaj okundu',x=>x.length===2&&x.every(m=>m.read_at))
}

async function privateChild() {
  await rpc(C,'clinic_clients',{},'Çocuk listede yok',x=>list(x)&&!contains({child_id:child})(x),child)
  for (const t of ['children','completions','completion_events','abc_events',...(link?['behavior_incidents','behavior_none_days']:[])])
    await read(C,t,(t==='children'?'id':t.startsWith('behavior_')?'link_id':'child_id')+'=eq.'+(t.startsWith('behavior_')?link:child),
      'RLS · sıfır satır',empty,!t.startsWith('behavior_')||!!link)
}
async function clinic() {
  phase='Mercek ayarları'
  for (const n of ['clinician_workspaces','clinic_plan_status','clinic_attention_summary','clinic_member_requests_mine',
    'clinician_verification_me','clinician_survey_me','clinic_invites_sweep']) await rpc(C,n)
  await rpc(C,'clinician_survey_save',{p_profession:null,p_challenges:[],p_features:[],p_intent:null,p_skipped:true})
  await rpc(C,'clinic_invite_stats',{p_days:30})
  const team=await rpc(C,'clinic_team',{},'Yalnız deneme uzmanı',x=>x.members.length===1&&x.members[0].id===C.id)
  await rpc(C,'clinic_invite_policy_set',{p_members_can_invite:team?.members_can_invite})
  const rooms=await read(C,'clinic_rooms','clinic_id=eq.'+C.cid)
  if (rooms) await rpc(C,'clinic_room_save',{p_id:rooms.find(r=>r.name==='E2E Oda')?.id??null,p_name:'E2E Oda',p_location:null,p_active:false})
  phase='Davet ve rıza'
  for (const decline of [true,false]) {
    const inv=await rpc(C,'clinic_create_invite',{p_kind:'family',p_label:label,p_parent_name:'Deneme Bir',
      p_parent_email:null,p_child_name:null,p_child_age_group:null},'Kod ve bağlantı',x=>x.code&&x.token)
    const p_key=inv?.code
    await edge('invite-info','?t='+inv?.token,has({status:'open',code:p_key}))
    await rpc(C,'clinic_invite_mark',{p_code:p_key,p_channel:'copy',p_revoke:false})
    const claim=await rpc(P,'claim_clinic_invite',{p_key},'Deneme uzmanı',has({clinician:'Deneme Uzman'}))
    await event(claim,'invite_claimed',[C])
    await rpc(P,'family_pending_invites',{},'Rıza bekliyor',contains({code:p_key}),claim)
    if (decline) {
      const d=await rpc(P,'family_decline_invite',{p_key},'Davet reddedildi',ok,claim)
      await event(d,'invite_declined',[C])
      continue
    }
    await privateChild()
    const accepted=await rpc(P,'family_accept_invite',{p_key,p_child:null,p_child_ids:[child],p_share_history:false,
      p_consent_version:'uzman-paylasim-v1',p_history_version:null},'Tek bağlantı',x=>x.link_ids?.length===1,claim)
    link=accepted?.link_ids[0]
    await event(accepted,'clinic_shared',[C])
  }
  await rpc(P,'family_pending_invites',{},'Bekleyen davet yok',empty,link)
  await rpc(P,'family_clinic_links',{},'Paylaşım açık',contains({link_id:link,child_id:child}),link)
  await rpc(C,'clinic_clients',{},'Uzman doğru çocuğu gördü',contains({link_id:link,child_id:child,child_name:name}),link)
  await read(C,'clinic_links','id=eq.'+link,'Etkin bağlantı',contains({status:'active',child_id:child}))
  await read(C,'completions','child_id=eq.'+child,'Üç sonuç',x=>x.length===3,link)
  await read(C,'completion_events','task_id=eq.'+book+'&order=id.asc','Sekiz olay doğru sırada',
    x=>x.map(v=>v.event).join(',')==='done,undo,decline,undo,done,retry,redo,approve',link)
  for (const t of ['messages','reward_requests']) await read(C,t,'child_id=eq.'+child,'Uzman göremez',empty,link)
  const p_link_id=link
  await rpc(P,'clinic_share_child',{p_clinic_id:C.cid,p_child_id:child,p_consent_version:'uzman-paylasim-v1'},'Aynı bağlantı',has({link_id:link}),link)
  await rpc(P,'clinic_link_history_set',{p_link_id,p_on:false,p_consent_version:null})
  await rpc(C,'clinic_link_parents',{p_link:link})
  await rpc(C,'clinic_inherited_records',{p_link_id})
  await rpc(C,'clinic_assign',{p_link_id,p_clinician_id:C.id,p_assigned:true})
  await rpc(C,'clinic_set_responsible',{p_link_id,p_clinician_id:C.id})
}
let behavior
async function observations() {
  phase='Hedef davranış'
  const target=await write(C,'clinic_target_behaviors',{id:uuid(),clinic_id:C.cid,link_id:link,title:'E2E Ağlama',
    log_types:['frequency'],started_at:day(-35)+'T12:00:00+03:00'})
  behavior=target?.[0].id
  await event(target,'target_behavior_added')
  await rpc(B,'family_target_behaviors',{},'Tek hedef',x=>x[0].behaviors.length===1,target)
  await rpc(G,'child_weekly_goal',{},'Geçmişsiz hedef yok',has({done:2,target:null}))
  await rpc(G,'claim_weekly_goal',{},'Hedef yok',has({error:'no_goal'}))
  const past=await review(B,daily,'approved',null,!!daily,day(sunday))
  await event(past,'task_approved',[G],{date:day(sunday)})
  for (const count of [2,3]) {
    const incident=await rpc(B,'family_incident_report',{p_link:link,p_behavior:behavior,
      p_occurred_at:count===2?day(sunday-1)+'T12:00:00+03:00':now(),p_count:count,p_duration_min:null,
      p_antecedent:'',p_consequence:'',p_strategy:'',p_response:null,p_other_behavior:''},'Olay kimliği',x=>typeof x==='string')
    await event(incident,'behavior_incident',[C])
    await read(C,'behavior_incidents','id=eq.'+incident,'Sıklık '+count,contains({count}))
    if (count===2) await rpc(B,'family_behavior_none',{p_link:link,p_behavior:behavior,p_day:day(sunday),p_on:true},'Sıfır günü',x=>x===true)
  }
  const abc=await write(B,'abc_events',{family_id:family,child_id:child,behavior:'E2E Oyun bitti'})
  await event(abc,'abc_event',[C])
  phase='Öneri ve program'
  for (const mode of ['direct','care_plan_publish','care_plan_publish_selected']) {
    const draft=mode!=='direct'
    const insert=await write(C,'clinic_task_suggestions',{link_id:link,clinic_id:C.cid,family_id:family,child_id:child,
      title:'E2E Su iç',emoji:'💧',difficulty:'easy',created_by:C.id,status:draft?'draft':'pending'})
    const id=insert?.[0].id
    await rpc(C,'clinic_update_suggestion',{p_id:id,p:{title:'E2E Su iç'}})
    await rpc(C,'clinic_set_suggestion_goal',{p_ids:[id],p_goal_id:null})
    const published=draft?await rpc(C,mode,{p_link_id:link,...(mode.endsWith('selected')?{p_hold:[]}:{})},'Taslak yayınlandı',ok,insert):insert
    const notice=await event(published,'clinic_suggestion')
    await read(P,'clinic_task_suggestions','id=eq.'+id,'Bekleyen öneri',contains({status:'pending'}))
    const changed=await write(P,'clinic_task_suggestions',{status:'declined',decided_at:now()},'PATCH','id=eq.'+id)
    const flush=await rpc(P,'family_suggestions_decided',{},'Bir karar',x=>x===1,changed)
    await event(flush,'suggestion_decided',[C])
    await state(notice,'clinic_suggestion',parents,!!changed)
    await read(C,'clinic_task_suggestions','id=eq.'+id,'Ret görünür',contains({status:'declined'}))
  }
  for (const t of ['clinic_behavior_phases','clinic_goals','clinic_notes','care_modules','goal_ratings',
    'care_module_goals','care_module_logs','clinic_plan_templates','clinic_routines','clinic_calendar_sources',
    'clinic_external_events','parent_training_data','clinicians','billing_plans'])
    await read(C,t,'limit=1')
  for (const t of ['care_module_logs','intake_answers','saved_templates','gift_items','parent_lessons','parent_stone_ledger'])
    await read(P,t,'limit=1')
  await rpc(P,'family_care_plan',{p_link_id:link})
}
async function sessions() {
  phase='Seans'
  const date=n=>day(n)+'T13:00:00+03:00'
  for (const n of ['clinic_busy','clinic_busy_elsewhere']) await rpc(C,n,{p_from:date(1),p_to:date(8)})
  const session=await rpc(C,'clinic_session_create',{p:{link_id:link,starts_at:date(3),duration_min:45,visible_to_family:true,kind:'individual'}},
    'Tek seans',x=>x.ids?.length===1)
  const id=session?.ids[0]
  const scheduled=await event(session,'session_scheduled')
  await rpc(P,'family_sessions',{},'Ailede randevu',contains({id}),id)
  const answer=await rpc(P,'family_session_respond',{p_id:id,p_response:'unavailable',p_note:'Okul gezisi'})
  await event(answer,'session_family_response',[C],{session_id:id})
  await state(scheduled,'session_scheduled',parents,answer!==undefined)
  await read(C,'clinic_sessions','id=eq.'+id,'Aile yanıtı',contains({family_response:'unavailable',family_note:'Okul gezisi'}))
  for (const withdraw of [true,false]) {
    const req=await rpc(P,'family_session_change_request',{p_id:id,p_options:[{date:day(5),part:'morning'}],p_note:null},'Talep',x=>x.id)
    const notices=await event(req,'session_change_requested',[C])
    const p_request=req?.id
    await read(C,'clinic_session_requests','id=eq.'+p_request,'Bekleyen değişiklik',contains({status:'pending'}))
    const decision=withdraw?await rpc(P,'family_session_change_withdraw',{p_request}):
      await rpc(C,'clinic_session_request_answer',{p_request,p_action:'keep',p_starts_at:null,p_note:null})
    if (!withdraw) await event(decision,'session_change_kept')
    await state(notices,'session_change_requested',[C],decision!==undefined)
  }
  const change=await rpc(C,'clinic_session_update',{p_id:id,p:{starts_at:date(4)},p_scope:'one'},'Saat değişti',has({updated:1}))
  await event(change,'session_changed')
  await rpc(C,'clinic_session_record_save',{p_session:id,p:{attendees:[],observation:'E2E',worked:'',next_step:'',agenda:[],homework:[]}})
  const note=await rpc(C,'clinic_session_family_note',{p_session:id,p_note:'E2E seans notu'},'Not iletildi',has({notified:true}))
  await event(note,'session_note')
  await read(C,'clinic_session_records','session_id=eq.'+id,'Not kaydedildi',contains({note_to_family:'E2E seans notu'}))
  const deleted=await rpc(C,'clinic_session_delete',{p_id:id,p_scope:'one'},'Bir seans silindi',x=>x===1)
  await event(deleted,'session_cancelled')
  const extra=await rpc(C,'clinic_session_create',{p:{link_id:link,starts_at:date(6),duration_min:45,visible_to_family:true,kind:'individual'}},
    'Ek seans',x=>x.ids?.length===1)
  await event(extra,'session_scheduled')
  const cancel=await rpc(C,'clinic_session_set_status',{p_id:extra?.ids[0],p_status:'cancelled',p_reason:null,p_waive:false})
  await event(cancel,'session_cancelled')
  await rpc(C,'clinic_session_delete',{p_id:extra?.ids[0],p_scope:'one'})
  const settings=await rpc(C,'clinic_session_settings',{},'Takvim ayarları',x=>!!x?.slot_minutes)
  const weekday=new Date(anchor+5*86400000).getUTCDay()||7
  const slot=await write(C,'clinic_availability',{clinic_id:C.cid,clinician_id:C.id,weekday,start_time:'09:00',end_time:'10:00',room_id:null,bookable:true})
  try {
    const enabled=await rpc(C,'clinic_session_settings_save',{p:{booking_enabled:true,slot_minutes:45,booking_horizon_days:14,booking_notice_hours:24}},
      'Rezervasyon açık',ok,settings&&slot)
    const slots=await rpc(P,'family_booking_slots',{p_link_id:link},'Beş gün sonra boş saat',
      x=>x.some(s=>local(s.starts_at)===day(5)),enabled!==undefined)
    const booked=await rpc(P,'family_book_slot',{p_link_id:link,p_starts_at:slots?.find(s=>local(s.starts_at)===day(5))?.starts_at},
      'Rezervasyon kimliği',x=>typeof x==='string')
    await event(booked,'session_booked',[C])
    const cancelled=await rpc(P,'family_session_cancel',{p_id:booked,p_note:'E2E'})
    await event(cancelled,'session_family_cancelled',[C])
    await rpc(C,'clinic_session_delete',{p_id:booked,p_scope:'one'})
    await rpc(P,'family_offer_respond',{p_id:id,p_accept:false},'Silinmiş seans teklif değil',has({denied:'P0002'}),deleted,['P0002'])
  } finally {
    if (settings) await rpc(C,'clinic_session_settings_save',{p:settings})
    if (slot) await remove(C,'clinic_availability',slot[0].id)
  }
}

let report, share
async function reports() {
  phase='R1 ve R2'
  const q='child_id=eq.'+child, l='link_id=eq.'+link
  const plan=await read(C,'tasks','routine_id=eq.'+routine,'Günlük rutin',contains({id:daily,recurring:true,repeat_kind:'daily'}),!!daily)
  const assigned=await read(C,'task_assignments',q,'Rutin çocuğa atandı',contains({task_id:daily}),!!daily)
  const results=await read(C,'completions',q,'Bugün iki onay',x=>x.filter(v=>v.status==='approved'&&v.date===today).length===2)
  const events=await read(C,'completion_events',q)
  const incidents=await read(C,'behavior_incidents',l+'&behavior_id=eq.'+behavior,'İki sıklık kaydı',x=>x.length===2)
  const zeros=await read(C,'behavior_none_days',l+'&behavior_id=eq.'+behavior,'Bir sıfır günü',x=>x.length===1&&x[0].day===day(sunday))
  const abc=await read(C,'abc_events',q,'ABC kaydı',contains({behavior:'E2E Oyun bitti'}))
  await read(C,'clinic_sessions',l+'&status=eq.done','Tamamlanmış seans yok',empty)
  const between=(d,a,b)=>d>=a&&d<=b
  let r1
  for (const [title,end,len,percent,count] of [['R1',sunday,28,4,2],['R2',-1,14,7,2],['R2 önceki',-15,14,0,0]]) {
    const a=day(end-len+1),b=day(end)
    const data=await step(C,title+' · rutin ve sıklık','%'+percent+' ve '+count+' olay',()=>{
      const t=plan.find(v=>v.id===daily)
      const planned=Array.from({length:len},(_,i)=>day(end-i)).filter(d=>between(d,t.start_date,t.end_date??b))
      const approved=results.filter(v=>v.task_id===daily&&v.status==='approved'&&planned.includes(v.date)).length
      const total=incidents.filter(v=>between(local(v.occurred_at),a,b)).reduce((sum,v)=>sum+(v.count??1),0)
      return {days:planned.length,percent:Math.round(100*approved/planned.length),total}
    },has({days:len,percent,total:count}),!!(plan&&assigned&&results&&incidents))
    if (title==='R1') r1=data
  }
  await step(C,'R2 · işlem günleri','Bir gün',()=>{
    const dates=[...incidents.map(i=>i.created_at),...zeros.map(z=>z.day),...abc.map(v=>v.created_at),
      ...results.map(v=>v.reviewed_at),...events.filter(v=>v.actor==='parent').map(v=>v.at)]
    return new Set(dates.filter(Boolean).map(local).filter(d=>between(d,day(-14),day(-1)))).size
  },x=>x===1,!!(incidents&&zeros&&abc&&results&&events))
  const period={start:day(sunday-27),end:day(sunday)}
  const content={v:1,child:{name},period,footer:'Ailenin uygulamada bıraktığı kayıtların özetidir; tanı ya da değerlendirme değildir.',
    sections:[{type:'text',title:'Ağlama',body:r1?.total+' olay'}]}
  share={p_link:link,p_title:'Davranış trendi',p_period_start:period.start,p_period_end:period.end,p_content:content}
  report=await rpc(C,'clinic_report_share',share,'R1 kimliği',x=>typeof x==='string',!!r1)
  const notice=await event(report,'report_shared',parents,{report_id:report})
  await rpc(C,'clinic_reports_sent',{p_link:link},'Tek rapor açılmadı',x=>x.length===1&&x[0].seen_at===null,!!report)
  await rpc(P,'family_reports',{p_child:child},'Yalnız R1',x=>x.length===1&&x[0].id===report,!!report)
  const opened=await rpc(P,'family_report',{p_id:report},'R1 içeriği aynı',has({content}))
  await state(notice,'report_shared',parents,!!opened)
  await rpc(C,'clinic_reports_sent',{p_link:link},'Açılış zamanı',x=>!!x[0].seen_at,!!opened)
}
async function goals() {
  phase='Haftalık hedef ve ekonomi'
  await rpc(G,'child_push_settings_me',{},'Başta kapalı, sessiz saat 20.30–07.00',has({enabled:false,quiet_from:'20:30',quiet_to:'07:00'}))
  await rpc(P,'parent_set_child_push',{p_child:child,p_enabled:true,p_quiet_from:'21:00',p_quiet_to:'07:30',p_school_quiet:true},
    'Sessiz saatler',has({quiet_from:'21:00'}))
  await rpc(G,'child_push_settings_me',{},'Oyunda sessiz saatler',has({enabled:true,quiet_from:'21:00',quiet_to:'07:30'}))
  await rpc(G,'child_weekly_goal',{},'9 adım, 2 tamam, hedef 3',has({assigned:9,done:2,auto:1,target:3}))
  await rpc(G,'claim_weekly_goal',{},'Hedefe ulaşılmadı',has({error:'not_reached'}))
  await rpc(P,'set_weekly_goal_cap',{p_child_id:child,p_cap:2})
  await rpc(P,'weekly_goal',{p_child_id:child},'Hedef iki',has({target:2,cap:2}))
  const won=await rpc(G,'claim_weekly_goal',{},'İki taş',has({ok:true,stones:2}))
  await event(won,'weekly_goal',parents,{target:2})
  await rpc(G,'child_weekly_goal',{},'Ödül alındı',has({claimed:true}))
  await me(35,5,4)
  await rpc(G,'claim_weekly_goal',{},'Tekrar alınamaz',has({error:'already_claimed'}))
  const given=await rpc(P,'give_reward',{p_child_id:child,p_reward_id:reward,p_quantity:1},'Kalan üç',has({balance:3}))
  await event(given,'reward_given',[G,B])
  const penalty=await rpc(P,'deduct_sun_stones',{p_child_id:child,p_amount:1,p_note:'E2E'},'Kalan iki',has({balance:2}))
  await event(penalty,'stones_deducted',[G,B])
  await read(G,'sun_stone_ledger','select=id,amount,note,created_at&reason=eq.penalty&order=created_at.desc&limit=10','Bir taş düşüldü',contains({amount:-1}))
  await rpc(G,'spend_coins',{p_tx:uuid(),p_item_id:'food_apple',p_quantity:1},'Elma sonrası 32 inci',has({ok:true,balance:32}))
  const adult=await task('Ebeveyn adımı',false,true)
  const balance=await rpc(P,'parent_task_done',{p_task_id:adult,p_date:today,p_done:true},'Hediye için taş',x=>x>=2)
  await read(P,'parent_completions','task_id=eq.'+adult,'Ebeveyn tamamladı',contains({user_id:P.id}),!!balance)
  const gift=await rpc(P,'send_gift',{p_child_id:child,p_item_id:'glasses_round',p_note:'E2E'},'Hediye gönderildi',x=>x.ok&&x.gift_id,!!balance)
  await event(gift,'gift',[G])
  await rpc(G,'child_gifts_pending',{},'Gözlük bekliyor',contains({id:gift?.gift_id}),!!gift)
  await rpc(G,'claim_child_gift',{p_id:gift?.gift_id},'Hediye alındı',x=>x===true)
  phase='Doğrudan onay'
  const checkTask=await task('Kontrol')
  const waiting=await status(checkTask,'pending')
  const notices=await event(waiting,'task_done',parents,{task_id:checkTask,status:'pending'})
  const approved=await review(P,checkTask,'approved',null,!!waiting)
  await event(approved,'task_approved',[G])
  await state(notices,'task_done',parents,approved!==undefined)
  await rpc(G,'mark_notifications_read',{},'Oyun bildirimleri okundu',x=>Number.isInteger(x)&&x>=0)
}
// Telefona gönderim. Uydurma cihaz anahtarı kaydedilir; sunucu bildirimi Apple'a gerçekten iletir, Apple anahtarı tanımaz ve push-apns
// anahtarı siler. Anahtarın silinmesi zincirin tamamının (tetikleyici → pg_net → push-apns → Apple) çalıştığını gösterir.
// Gerçek bir telefona hiçbir şey gitmez.
const nap = ms => new Promise(r=>setTimeout(r,ms))
const clock = min => new Intl.DateTimeFormat('tr-TR',{timeZone:'Europe/Istanbul',hour:'2-digit',minute:'2-digit',hourCycle:'h23'}).format(new Date(Date.now()+min*60000))
async function device(u) {
  u.device=(uuid()+uuid()).replaceAll('-','')
  return rpc(u,'register_push_token',{p_token:u.device,p_app:u.role,p_platform:'ios'},'Deneme telefonu kaydı')
}
const known = async u => (await http(u,'/rest/v1/push_tokens?select=token&token=eq.'+u.device)).length===1
const pushed = (u,kind,ready=true,seconds=30) => step(u,'push '+kind,'Tek bildirim, telefona gönderildi',async()=>{
  for (const until=Date.now()+seconds*1000;;) {
    const n=await http(u,'/rest/v1/notifications?select=id,push,apns_sent_at&user_id=eq.'+u.id+'&kind=eq.'+kind+'&id=gt.'+u.last)
    const waiting=await known(u)
    if (n.length===1&&n[0].push&&n[0].apns_sent_at&&!waiting) { u.last=n[0].id; return true }
    if (n.length>1) throw new Failure('Birden çok bildirim')
    if (n.length&&!n[0].push) throw new Failure('Yalnız uygulama içinde kaldı')
    if (Date.now()>until) throw new Failure(!n.length?'Bildirim üretilmedi':!n[0].apns_sent_at?'Gönderim işlevi çalışmadı':'Apple’a ulaşmadı')
    await nap(1500)
  }
},ok,!!u.device&&ready)
const quietly = (u,what,ready=true) => step(u,'push yok',what,async()=>{
  await nap(6000)
  if (!await known(u)) throw new Failure('Telefona gönderildi')
  return true
},ok,!!u.device&&ready)
async function phones() {
  phase='Telefona gönderim'
  const one=await task('Telefon bir'), two=await task('Telefon iki')
  await rpc(P,'parent_set_child_push',{p_child:child,p_enabled:true,p_quiet_from:clock(360),p_quiet_to:clock(420),p_school_quiet:false},'Sessiz saat şimdi değil',has({enabled:true}))
  await rpc(P,'parent_set_child_reminders',{p_child:child,p_cap:3,p_paused_until:null})
  for (const u of [P,B,G]) { await baseline(u); await device(u) }
  await read(P,'push_tokens','select=session_id&token=eq.'+P.device,'Anahtar oturumuyla kayıtlı',x=>!!x[0]?.session_id)
  const done=await status(one,'pending','pending',!!one)
  for (const u of parents) await pushed(u,'task_done',!!done)
  await quietly(G,'Kendi işareti çocuğa gitmez',!!done)
  const retry=await review(P,one,'retry','Bir daha',!!done)
  await quietly(G,'"Tekrar dene" çocuğun telefonuna gitmez',retry!==undefined)
  await baseline(G)
  const again=await status(one,'pending','pending',retry!==undefined)
  const approved=await review(P,one,'approved','',!!again)
  await pushed(G,'task_approved',approved!==undefined)
  await device(G)
  const three=await task('Telefon üç')
  await quietly(G,'Günün ikinci haberi gitmez')
  if (clock(0)>'23:45') return skip(G,'push task_reminder','Gün dönümü','Hatırlatma saatinde')
  await baseline(G)
  const at=clock(1.3)
  const set=await write(P,'tasks',{reminder:at},'PATCH','id=eq.'+two)
  await pushed(G,'task_reminder',!!set,170)
  // Sessiz saate takılan adımın saati değişince aynı gün yeniden hatırlatılır (20261228100000_reminder_retime.sql)
  const calm=(from,to,what)=>rpc(P,'parent_set_child_push',{p_child:child,p_enabled:true,p_quiet_from:clock(from),p_quiet_to:clock(to),p_school_quiet:false},what,has({enabled:true}))
  await device(G)
  await calm(-60,60,'Sessiz saat şimdi')
  const hushed=await write(P,'tasks',{reminder:clock(0)},'PATCH','id=eq.'+three)
  const held=await step(P,'GET child_reminder_log','Sessiz saate takıldı',async()=>{
    for (const until=Date.now()+100e3;;) {
      const x=(await http(P,'/rest/v1/child_reminder_log?select=skipped&task_id=eq.'+three))[0]
      if (x) return x.skipped
      if (Date.now()>until) throw new Failure('Kayıt oluşmadı')
      await nap(3000)
    }
  },x=>x==='quiet',!!hushed)
  await calm(360,420,'Sessiz saat bitti')
  const retimed=await write(P,'tasks',{reminder:clock(1.3)},'PATCH','id=eq.'+three)
  await pushed(G,'task_reminder',!!held&&!!retimed,170)
}
async function lessonsForParent() {
  const lessons=await rpc(P,'family_lessons',{},'Ders kataloğu',x=>list(x.catalog))
  const p_key=lessons?.catalog.find(v=>v.status==='published')?.key
  if (p_key) {
    const started=await rpc(P,'parent_lesson_start',{p_key})
    await rpc(P,'parent_lesson_open',{p_key},'Ders açıldı',ok,!!started)
    await rpc(P,'parent_lesson_practice',{p_key,p_day:today,p_done:true},'Bugün çalışıldı',has({ok:true}),!!started)
    await rpc(P,'parent_lesson_finish',{p_key},'Ders bitti',ok,!!started)
  } else if (lessons) exclude('parent_lesson_start parent_lesson_open parent_lesson_practice parent_lesson_finish','Yayımlanmış ders yok')
}
async function training() {
  phase='Ebeveyn eğitimi'
  const off='özellik kapalı'
  const parentOff=P.config?.flags && P.config.flags.parent_training!==true
  const clinicianOff=C.config?.flags && C.config.flags.parent_training!==true
  if (parentOff) {
    await rpc(P,'family_lessons',{},'42501 · feature_off',ok,true,
      data=>data?.code==='42501' && matchesHint(data,'feature_off'))
    for (const action of ['start','open','practice','finish']) skip(P,'parent_lesson_'+action,off)
  } else await lessonsForParent()

  const draft={clinic_id:C.cid,link_id:link,created_by:C.id,parent_id:P.id,parent_name:'Deneme Bir',
    title:'E2E Eğitim',status:'draft',started_at:now(),updated_at:now(),seen_at:now()}
  if (clinicianOff) {
    await step(C,'POST parent_trainings','42501 · RLS reddi',()=>
      http(C,'/rest/v1/parent_trainings','POST',draft,
        data=>data?.code==='42501' && /row-level security/i.test(data.message),true),ok,!!C.token && !missing(draft))
    for (const call of ['POST parent_training_modules','POST parent_training_tasks','POST parent_training_todos',
      'PATCH parent_trainings','clinic_training_remind','DELETE parent_trainings']) skip(C,call,off)
  }
  if (parentOff || clinicianOff) {
    for (const call of ['family_trainings','family_training_module_complete','family_training_log',
      'family_training_todo_set','family_kept_trainings']) skip(P,call,off)
    for (const kind of ['training_assigned','training_reminder']) skip(P,'GET notifications',off,kind)
    for (let i=0;i<3;i++) skip(C,'GET notifications',off,'training_activity')
  }
  if (clinicianOff) return
  const t=await write(C,'parent_trainings',draft)
  const training_id=t?.[0].id
  const mod=await write(C,'parent_training_modules',{training_id,item_key:'baslarken_r',position:0})
  const exercise=await write(C,'parent_training_tasks',{training_id,title:'E2E Tekrar',measure:'frequency',position:0})
  const todo=await write(C,'parent_training_todos',{training_id,title:'E2E Oku'})
  const active=await write(C,'parent_trainings',{status:'active',activated_at:now()},'PATCH','id=eq.'+training_id)
  if (!parentOff) await event(active,'training_assigned',[P])
  if (!parentOff) await rpc(P,'family_trainings',{},'Atanan eğitim',contains({id:training_id}),!!active)
  const remind=await rpc(C,'clinic_training_remind',{p_training:training_id},'Hatırlatma',x=>x===true,!!active)
  if (!parentOff) await event(remind,'training_reminder',[P])
  if (!parentOff) for (const [n,args] of [
    ['family_training_module_complete',{p_module:mod?.[0].id,p_answers:null,p_correct:null,p_total:null}],
    ['family_training_log',{p_task:exercise?.[0].id,p_day:null,p_count:2,p_successes:null,p_attempts:null,p_minutes:null,p_reflection:''}],
    ['family_training_todo_set',{p_todo:todo?.[0].id,p_done:true,p_rating:4,p_reflection:''}]
  ]) await event(await rpc(P,n,args,'Eğitim ilerledi',ok,!!active),'training_activity',[C])
  if (t) await remove(C,'parent_trainings',training_id)
  if (!parentOff) await rpc(P,'family_kept_trainings')
}
async function revoke() {
  phase='Rıza geri çekme'
  const end=await rpc(P,'revoke_clinic_link',{p_link_id:link})
  await event(end,'clinic_revoked',[C])
  await rpc(P,'family_clinic_links',{},'Etkin paylaşım yok',empty,end!==undefined)
  await rpc(P,'family_target_behaviors',{},'Hedef yok',empty,end!==undefined)
  await rpc(P,'family_report',{p_id:report},'Aile raporu korundu',has({content:share?.p_content}),end!==undefined)
  if (end!==undefined) await privateChild()
  await rpc(C,'clinic_report_share',share,'Rızasız rapor reddedildi',has({denied:'42501'}),end!==undefined&&!!report,['42501'])
}

function exclude(names,reason) {
  for (const n of names.split(' ')) exclusions.set(n,reason)
}

exclude('kvkk_request_create','Gerçek KVKK başvuru kuyruğu')
exclude('redeem_guest_pass','Deneme süresini veya abonelik haklarını değiştirir')
exclude('clinician_verification_start clinician_verification_submit','Gerçek mesleki belge ve doğrulama kuyruğu')
exclude('clinic_workspace_create clinician_personal_workspace','Kalıcı çalışma alanı ve plan kaydı oluşturabilir')

async function boundaries() {
  phase='Takvim ve ekip sınırları'
  const feeds=await read(C,'clinic_calendar_feeds','select=show_initials')
  if (feeds) {
    await rpc(C,'clinic_calendar_feed',{p_action:'get',p_initials:null},'Takvim anahtarı',x=>!!x.token)
    if (!feeds.length) await rpc(C,'clinic_calendar_feed',{p_action:'delete',p_initials:null})
  }
  // Dış URL kaydetmeden, var olmayan kaydı kaldırma ve işaretleme yolları.
  await rpc(C,'clinic_calendar_source_save',{p_url:null,p_label:null,p_remove:uuid()},'Olmayan kaynak kaldırılamadı',x=>x===null)
  await rpc(C,'clinic_external_event_mark',{p_event:uuid(),p_link:null,p_kind:'individual',p_mode:'in_person',p_ignore:true},
    'Dış etkinlik yok',has({denied:'P0002'}),true,['P0002'])
  const personal=await rpc(C,'clinician_personal_code',{p_rotate:false},'Kişisel kod',x=>typeof x==='string')
  await rpc(C,'clinic_member_request',{p_code:personal},'Kendi kodu reddedildi',has({error:'self'}))
  const p_request=uuid()
  await rpc(C,'clinic_member_request_cancel',{p_request},'Olmayan talebi iptal etkisiz')
  await rpc(C,'clinic_member_respond',{p_request,p_accept:false},'Açık talep yok',has({error:'closed'}))
  await rpc(C,'clinic_member_remove',{p_clinician:C.id},'Sahip çıkarılamaz',has({denied:'P0001'}),true,['P0001'])
  await rpc(C,'clinic_leave',{},'Sahip ayrılamaz',has({denied:'P0001'}),true,['P0001'])
}
async function isolation() {
  phase='Hesap sınırı'
  const me=await rpc(C,'clinician_me',{},'E2E klinik sahibi',x=>x.id===C.id&&x.clinic===clinicName&&x.role==='owner'&&x.access&&x.clinic_id)
  if (!me) return
  C.cid=me.clinic_id
  const team=await rpc(C,'clinic_team',{},'Tek deneme uzmanı',x=>x.members.length===1&&x.members[0].id===C.id)
  for (const u of parents) {
    const profiles=await read(u,'profiles','select=id,family_id','Yalnız deneme ebeveynleri',
      x=>x.some(v=>v.id===u.id&&v.family_id)&&x.every(v=>parents.some(a=>a.id===v.id)))
    u.family=profiles?.find(v=>v.id===u.id)?.family_id
  }
  family=P.family
  if (!team||!family||!B.family) return
  if (!await rpc(C,'clinic_clients',{},'Yalnız deneme ailesi',x=>list(x)&&x.every(v=>v.family_id===family))) return
  if (family!==B.family) {
    for (const t of ['children','tasks','rewards']) {
      if (!await read(B,t,'family_id=eq.'+B.family,'İkinci aile boş',empty)) return
    }
    if (!await rpc(B,'family_clinic_links',{},'İkinci aile bağlantısız',empty)) return
  }
  return true
}
async function run() {
  if (!key||!password||!/^https:\/\/[a-z0-9-]+\.supabase\.co$/.test(base)||key.startsWith('sb_secret_')) {
    record(P,'Ortam','Supabase HTTPS adresi, yayın anahtarı ve parola','KALDI','Ortam eksik veya geçersiz')
    return
  }
  phase='Oturum'
  for (const u of [P,B,C]) {
    await login(u)
    if (confirmEmail) return
  }
  phase='Herkese açık işlevler'
  await edge('health','',x=>!!x?.status&&x.status!=='fail')
  await edge('legal','?format=json',x=>list(x)&&x.length>0)
  await edge('site-beacon','',has({denied:'405'}),['405'])
  if (!parents.every(u=>u.token)||!C.token||!await isolation()) return
  phase='Başlangıç temizliği'
  await baseline(C)
  if (!await cleanup()) return
  try {
    for (const u of [P,B,C]) { await baseline(u); await common(u) }
    const config=P.config
    const referral=config?.billing?.referral ?? config?.app?.billing?.referral ?? config?.flags?.referral ?? config?.app?.referral
    if (config && !referral)
      await rpc(P,'create_guest_pass',{},'P0001 · referral_off',ok,true,
        data=>data?.code==='P0001' && matchesHint(data,'referral_off'))
    else await rpc(P,'create_guest_pass',{},'Misafir kodu',x=>!!x.code)
    await setup(family===B.family)
    if (child&&G.token) {
      await work()
      await rewards()
      await messages()
    }
    if (child) await clinic()
    if (link) {
      await device(C)
      await observations()
      await step(C,'push','Uzmanın telefonuna gönderildi',async()=>{
        for (let i=0;i<15;i++) { if (!await known(C)) return true; await nap(2000) }
        throw new Failure('Apple’a ulaşmadı')
      },ok,!!C.device)
      await sessions()
      await reports()
      await training()
    }
    if (child&&G.token) await goals()
    if (child&&G.token) await phones()
    if (link) await revoke()
    await boundaries()
    phase='Deneme cihazı'
    for (const u of [P,C,G]) {
      const p_token='e2e-'+uuid()
      try { await rpc(u,'register_push_token',{p_token,p_app:u.role,p_platform:'ios'}) }
      finally { await rpc(u,'unregister_push_token',{p_token}) }
    }
  } finally {
    phase='Son temizlik'
    await cleanup()
    const members=await read(B,'profiles','select=id,family_id','İkinci ebeveyn deneme ailesinde',
      x=>x.length===2&&parents.every(u=>contains({id:u.id,family_id:family})(x)))
    // Silinen hesap sonraki koşuda yeniden e-posta onayı ister; bu yüzden yalnız istenince denenir (workflow: hesap_sil)
    if (process.env.E2E_HESAP_SIL==='true') await rpc(B,'delete_account',{},'Yalnız ikinci ebeveyn silindi',ok,!!members&&B.id!==P.id)
    else exclusions.set('delete_account','Yalnız hesap_sil seçilince')
  }
}
function finish() {
  phase='Kapsam'
  for (const [n,u] of inventory) if (!tried.has(n)&&!rows.some(r=>r[2]===n))
    skip(u,n,exclusions.get(n)??previous)
  for (const [u,n,why] of [
    [C,'invite-email / support / clinician-verify','Gerçek e-posta veya doğrulama'],
    [P,'SMS / parola sıfırlama / e-posta değişikliği','Gerçek ileti gönderir'],
    [C,'clinic-billing / billing-webhook','Ödeme veya abonelik'],
    [C,'calendar-import','Dış takvime bağlanır'],
    [P,'social','Sosyal paylaşım'],
    [P,'admin_notify ve diğer admin işlevleri','Admin rolü yok'],
    [C,'delete_account (uzman)','Yalnız ikinci ebeveyn silinir'],
    [P,'delete_account (birinci ebeveyn)','Yalnız ikinci ebeveyn silinir']
  ]) skip(u,n,why)
  const count=s=>rows.filter(r=>r[4]===s).length
  const called=[...inventory.keys()].filter(n=>tried.has(n)).length
  const md=['## Canlı deneme','',called+'/'+inventory.size+' istemci RPC’si denendi. '+
    ['GEÇTİ','KALDI','ATLANDI'].map(s=>s+' '+count(s)).join(' · '),'',
    ...(confirmEmail?['SQL Editor’de çalıştırıp yeniden başlatın.','','~~~sql',confirmation,'~~~','']:[]),
    '| Adım | Uygulama | Çağrı | Beklenen | Sonuç | Kısa hata |','|---|---|---|---|---|---|',
    ...rows.map(r=>'| '+r.join(' | ')+' |'),''].join('\n')
  console.log(md)
  if (count('KALDI')) process.exitCode=1
  if (summary) appendFileSync(summary,md)
}
try { await run() }
catch { record(P,'Senaryo','Kesintisiz akış','KALDI','Beklenmeyen betik hatası') }
finally { finish() }
