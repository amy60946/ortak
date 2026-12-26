# Canlı deneme

Bu iş **canlı Supabase’e yazar**. Moyo, Moyo Oyun ve Moyo Mercek oturumlarıyla aile davetini, çocuk cihazını, görevleri, ödülleri, postayı, uzman rızasını, seansları, eğitimi ve raporları sınar. Bildirimleri alıcının oturumuyla okur. R1 ve R2 oranlarını İstanbul tarihine göre hesaplar. Rıza öncesi ve sonrasında uzmanın erişimini denetler.

## Başlatma

1. GitHub’da **Settings → Secrets and variables → Actions** altında iki repository secret ekleyin. `SUPABASE_PUBLISHABLE_KEY` projenin yayınlanabilir anahtarı, `E2E_PASSWORD` yalnız bu hesaplar için güçlü bir parola olmalı. Yönetici anahtarı kullanmayın.
2. **Actions → Canlı deneme → Run workflow** yolunu izleyin. Varsayılan adres `https://uhelhxqgpcjemadhsifx.supabase.co`. İsteğe bağlı `SUPABASE_URL` secret’ı adresi değiştirir. Projede anonim giriş açık olmalı.
3. E-posta onayı gerekiyorsa kayıt sırasında iş durur. Supabase SQL Editor’de aşağıdaki satırı çalıştırıp işi yeniden başlatın. Yeni hesap oluşturuldukça bu adım tekrarlanabilir.

```sql
update auth.users set email_confirmed_at = now() where email like 'e2e-%@moyoapp.com.tr' and email_confirmed_at is null;
```

Bu SQL, kalıba uyan tüm onaysız adresleri etkiler. İkinci ebeveynin hesabı yalnız **hesap_sil** seçilirse silinir; silinirse sonraki koşuda yeniden kaydolur ve bu adım tekrarlanır. Auth, kayıt sırasında deneme adreslerine onay e-postası gönderebilir.

Konsol ve Actions özeti her adımın sonucunu gösterir. KALDI varsa çıkış kodu 1 olur. ATLANDI satırında neden yazılıdır. Yerelde aynı ortam değişkenleriyle `ortak` dizininde `node tools/canli-deneme/canli.mjs` çalıştırılabilir. Node 22 yeterlidir. Aynı anda iki deneme başlatmayın.

## Telefona gönderim

Her uygulama için uydurma bir cihaz anahtarı kaydedilir. Sunucu bildirimi Apple’a gerçekten iletir, Apple anahtarı tanımaz ve `push-apns` anahtarı siler. Anahtarın silinmesi, tetikleyiciden Apple’a kadar zincirin çalıştığını gösterir. Gerçek bir telefona hiçbir şey gitmez. Çocuğa hatırlatma da bir dakika sonrasına kurulup beklenir. Bildirimin telefonda görünmesi bu işle denenemez.

## Canlıda ne kalır?

- `e2e-ebeveyn1@moyoapp.com.tr` ve ailesi ile `e2e-uzman@moyoapp.com.tr` ve kliniği korunur. Bu hesapları yalnız deneme için kullanın. `e2e-ebeveyn2@moyoapp.com.tr` için son çağrı aile üyeliği doğrulandıktan sonra `delete_account` olur. Ayrı bir aileden ayrılma RPC’si yoktur.
- Başta ve sonda deneme ailesindeki `E2E ` başlıklı görev ve ödüller, `Deneme Çocuk` kayıtları, cihaz bağları, etkin klinik paylaşımları ve açık E2E davetleri temizlenir. Çocuğa bağlı veriler veritabanındaki silme kurallarına tabidir. Sonuç tablosunda temizlik hatalarını kontrol edin.
- Anonim Auth kullanıcıları, kod ve davet geçmişi, misafir kodu, kişisel uzman kodu, pasif deneme odası, bildirimler, ebeveyn taş ve ders geçmişi, ayarlar, anket, oturum ve analitik kayıtları kalabilir. Takvim ayarları geri yüklenir ve geçici saat silinir. Zorla durdurulan işte temizlik tamamlanmayabilir. Canlı çağrılar tek işlem içinde geri alınamaz.

## RPC kapsamı

İstemci kaynaklarında Moyo 66, Mercek 67, Oyun 25 ad kullanıyor. Ortak adlar bir kez sayıldığında 138 RPC var. Aşağıdaki 132 ad normal akışta denenir. Gerçek çağrı sayısı her çalışmanın özetindedir.

- `cancel_reward_request`, `care_plan_publish`, `care_plan_publish_selected`, `child_balance`, `child_gifts_pending`, `child_me`
- `child_messages`, `child_push_settings_me`, `child_record_boost`, `child_send_message`, `child_set_decline_reason`, `child_set_status`
- `child_tasks`, `child_weekly_goal`, `claim_child_gift`, `claim_clinic_invite`, `claim_weekly_goal`, `claim_welcome_coins`
- `client_config`, `clinic_assign`, `clinic_attention_summary`, `clinic_busy`, `clinic_busy_elsewhere`, `clinic_calendar_feed`
- `clinic_calendar_source_save`, `clinic_clients`, `clinic_create_invite`, `clinic_external_event_mark`, `clinic_inherited_records`, `clinic_invite_mark`
- `clinic_invite_policy_set`, `clinic_invite_stats`, `clinic_invites_list`, `clinic_invites_sweep`, `clinic_leave`, `clinic_link_history_set`
- `clinic_link_parents`, `clinic_member_remove`, `clinic_member_request`, `clinic_member_request_cancel`, `clinic_member_requests_mine`, `clinic_member_respond`
- `clinic_plan_status`, `clinic_report_share`, `clinic_reports_sent`, `clinic_room_save`, `clinic_session_create`, `clinic_session_delete`
- `clinic_session_family_note`, `clinic_session_record_save`, `clinic_session_request_answer`, `clinic_session_set_status`, `clinic_session_settings`, `clinic_session_settings_save`
- `clinic_session_update`, `clinic_set_responsible`, `clinic_set_suggestion_goal`, `clinic_share_child`, `clinic_team`, `clinic_training_remind`
- `clinic_update_suggestion`, `clinician_me`, `clinician_notification_prefs`, `clinician_notification_prefs_set`, `clinician_personal_code`, `clinician_survey_me`
- `clinician_survey_save`, `clinician_verification_me`, `clinician_workspaces`, `create_guest_pass`, `create_invite_code`, `decide_reward_request`
- `deduct_sun_stones`, `delete_account`, `family_accept_invite`, `family_access`, `family_behavior_none`, `family_book_slot`
- `family_booking_slots`, `family_care_plan`, `family_clinic_links`, `family_decline_invite`, `family_incident_report`, `family_kept_trainings`
- `family_lessons`, `family_offer_respond`, `family_pending_invites`, `family_report`, `family_reports`, `family_session_cancel`
- `family_session_change_request`, `family_session_change_withdraw`, `family_session_respond`, `family_sessions`, `family_suggestions_decided`, `family_target_behaviors`
- `family_training_log`, `family_training_module_complete`, `family_training_todo_set`, `family_trainings`, `game_save_get`, `game_save_put`
- `give_reward`, `join_family`, `legal_accept`, `legal_documents_for`, `legal_pending`, `mark_messages_read`
- `mark_notifications_read`, `my_kvkk_requests`, `my_referrals`, `parent_lesson_finish`, `parent_lesson_open`, `parent_lesson_practice`
- `parent_lesson_start`, `parent_notification_prefs`, `parent_notification_prefs_set`, `parent_setup_complete`, `parent_task_done`, `redeem_child_code`
- `register_push_token`, `request_reward`, `review_completion`, `revoke_clinic_link`, `send_gift`, `set_child_age_band`
- `spend_coins`, `sun_stones_spendable`, `track_events`, `track_session`, `unlink_child_device`, `unregister_push_token`

SQL lansman senaryosundan ayrıca `parent_set_child_push`, `set_weekly_goal_cap` ve `weekly_goal` çağrılır.

Tek uzmanla ekip üyeliği ve ayrılma, boş belgeyle `legal_accept`, silinmiş seansla `family_offer_respond` ve olmayan takvim kaydıyla dış kaynak işlemleri ret veya etkisiz işlem olarak sınanır. `clinic_share_child` mevcut bağı tekrar kullanır. Push anahtarı sentetiktir ve hemen kaldırılır. Yayımlanmış ders bulunmazsa dört ders adımı atlanır. Uygulama ekranları ve cihazlara gerçek teslimat sınanmaz.

### Atlananlar

- `redeem_guest_pass` deneme süresini değiştirebilir.
- `clinic_workspace_create` ve `clinician_personal_workspace` kalıcı çalışma alanı ve plan kaydı açabilir.
- `clinician_verification_start` ve `clinician_verification_submit` mesleki doğrulama sürecini başlatır. `kvkk_request_create` gerçek başvuru açar.
- Ödeme, abonelik, gerçek e-posta ve SMS gönderimi, dış takvim alma, sosyal paylaşım ve yönetici işlemleri yapılmaz. Herkese açık GET kontrolleri `health`, `legal` ve `invite-info` içindir. `site-beacon` yalnız POST kabul ettiği için GET ile 405 beklenir.
