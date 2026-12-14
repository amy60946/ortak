# Tek son sürüm (14 Aralık 2026, kullanıcı kararı: "tek gerçek son versiyon ile ilerleyelim")

Apple incelemesi için kullanılan geçici temiz görünüm (`legal_review_mode`) artık gerekmez: herkese açık metinlerde taslak işareti, iç not ve boş süre kalmadı. Metinler yayımlanınca (yönetim paneli › Hukuk › Yayımla) "TASLAK" bandı da kalkar.

| Dosya | Önce | Sonra | Dayanak |
|---|---|---|---|
| 10, 11 | Tablo satırlarında "*" ve dipnot "Avukatın teyit edeceği dayanak(lar)" | Çıktı | İç not |
| 12 | Dış takvim saklama: `[SÜRE]` (okuma aralığı …) | "Okuma aralığı: bugünden 14 gün önce ile 60 gün sonrası; eşitlemede yenilenir" | Ürünün kendi kuralı |
| 22 14.3 | Haklı sebepsiz fesih `[SÜRE]` (öneri: 30 gün); hizmet sona erdirme `[SÜRE]` (öneri: 90 gün) | 30 gün; 90 gün | B2B SaaS uygulaması (SimplePractice, TherapyNotes: 30 gün fesih bildirimi; hizmet kapanışında 90 gün veri alma süresi yaygın) |
| 23 11.1 | Başvuruyu uzmana iletme `[SÜRE]` (öneri: 5 iş günü) | 5 iş günü | KVKK md. 13 (30 gün) içinde uzmana yeterli süre |
| 23 13.2-b | Derhal fesihte silme `[SÜRE]` | 30 gün | GDPR DPA uygulaması (sözleşme sonunda 30 gün içinde iade / silme), Supabase DPA ile uyumlu |
| 41 6. bölüm | Acil değişiklikte bildirim `[SÜRE]` (öneri: 7 gün) | En geç 7 gün | Sağlayıcı DPA'larındaki acil alt işleyen değişikliği uygulaması |
| 44 | "[T.C. kimlik numarası … avukat kararı.]" | Çıktı (uygulama içi başvuruda T.C. kimlik numarası istenmez; hesap kimliği yeterli) | Veri en aza indirme (KVKK md. 4) |
| 30 | Rıza blokları "Durum: TASLAK — avukat onayı bekler"; "Kayıt ve sürüm" teknik alt bölümleri | "Durum: Yürürlükte"; teknik alt bölümler iç not (yayımlanmaz) | İç not |
| Bütün künyeler | "Durum: TASLAK — avukat onayı bekler" | "Durum: Son sürüm (14 Aralık 2026)" | Kullanıcı kararı |

"Kısaca" bölümleri kalır (benchmark: katmanlı aydınlatma, Hiwell ve Evital'de de var). Avukata kalan tek soru değişmedi (`avukata-sorular-2026-12-14.md`).
