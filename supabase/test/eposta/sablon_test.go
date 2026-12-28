// Supabase Auth e-posta şablonları gerçek motorda (Go html/template; supabase/auth internal/mailer/templatemailer) çalışıyor mu,
// doğru markayı ve doğru bağlantıyı veriyor mu. Çalıştır: cd supabase/test/eposta && go test ./...
// EPOSTA_CIKTI=<klasör> verilirse üretilen e-postalar oraya yazılır (önizleme).
package eposta

import (
	"bytes"
	"html/template"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

const (
	aile   = "https://ebeveyn.leikki.com.tr/auth"
	mercek = "https://uzman.leikki.com.tr/auth"
	// önceki alan adı: telefonda eski sürümü kalan kişi bunu gönderir
	eskiAile   = "https://ebeveyn.moyoapp.com.tr/auth"
	eskiMercek = "https://uzman.moyoapp.com.tr/auth"
	conf   = "https://ornek.supabase.co/auth/v1/verify?token=pkce_abc123&type=signup&redirect_to=x"
)

var tur = map[string]string{"confirm": "email", "invite": "invite", "magic_link": "magiclink", "recovery": "recovery", "email_change": "email_change",
	"reauthentication": "", "password_changed": ""}

func uret(t *testing.T, ad string, veri map[string]any) string {
	t.Helper()
	b, err := os.ReadFile(filepath.Join("..", "..", "templates", "auth", ad+".html"))
	if err != nil {
		t.Fatal(err)
	}
	s, err := template.New("").Parse(string(b))
	if err != nil {
		t.Fatalf("%s: %v", ad, err)
	}
	var out bytes.Buffer
	if err := s.Execute(&out, veri); err != nil {
		t.Fatalf("%s: %v", ad, err)
	}
	return out.String()
}

func TestSablonlar(t *testing.T) {
	uzman := map[string]any{"account": "clinician"}
	durumlar := []struct {
		ad, donus string // donus "" = motor RedirectTo vermez
		hesap     map[string]any
		mercekMi  bool
		yeni      bool // token_hash bağlantısı
	}{
		{"aile", aile, map[string]any{"name": "A"}, false, true},
		{"eski-aile", eskiAile, uzman, false, true},
		{"eski-mercek", eskiMercek, nil, true, true},
		{"aile-google", aile, map[string]any{"account": "parent"}, false, true},
		{"mercek", mercek, uzman, true, true},
		{"mercek-yarim-kayit", mercek, nil, true, true},
		{"donus-yok-uzman", "", uzman, true, false},
		{"donus-yok-ebeveyn", "", nil, false, false},
		{"panel", "https://admin-panel.amy60946.workers.dev/", map[string]any{}, false, false},
		{"eski-derleme", "clinicapp://auth", uzman, true, false},
	}
	for ad, tip := range tur {
		for _, d := range durumlar {
			veri := map[string]any{"SiteURL": "https://ebeveyn.leikki.com.tr", "ConfirmationURL": conf, "Email": "ayse@example.com",
				"NewEmail": "yeni@example.com", "Token": "482913", "TokenHash": "pkce_abc123", "Data": d.hesap}
			if d.donus != "" {
				veri["RedirectTo"] = d.donus
			}
			h := uret(t, ad, veri)
			isim, simge, oteki := "Leikki", "https://leikki.com.tr/img/apple-touch-icon.png", "https://mercek.leikki.com.tr/assets/icon.png"
			if d.mercekMi {
				isim, simge, oteki = "Leikki Mercek", oteki, simge
			}
			yer := ad + "/" + d.ad
			if !strings.Contains(h, ">"+isim+"</td>") || !strings.Contains(h, `src="`+simge+`"`) || strings.Contains(h, oteki) {
				t.Errorf("%s: marka yanlış", yer)
			}
			for _, kotu := range []string{"ZgotmplZ", "{{", "<no value>", "&lt;nil&gt;", "undefined"} {
				if strings.Contains(h, kotu) {
					t.Errorf("%s: %q kaldı", yer, kotu)
				}
			}
			if tip != "" {
				beklenen := `href="` + template.HTMLEscapeString(conf) + `"`
				if d.yeni {
					beklenen = `href="` + d.donus + `?token_hash=pkce_abc123&amp;type=` + tip + `"`
				}
				if n := strings.Count(h, beklenen); n != 2 { // düğme + yedek bağlantı
					t.Errorf("%s: bağlantı %d kez (2 olmalı): %s", yer, n, beklenen)
				}
			}
			if k := os.Getenv("EPOSTA_CIKTI"); k != "" {
				_ = os.WriteFile(filepath.Join(k, ad+"--"+d.ad+".html"), []byte(h), 0o644)
			}
		}
	}
}
