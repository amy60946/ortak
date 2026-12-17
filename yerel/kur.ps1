# Moyo pencerelerini yerel bilgisayarda kurar ya da gunceller (Windows).
# Kullanim: Moyo klasorunde PowerShell acip
#   irm https://raw.githubusercontent.com/amy60946/ortak/main/yerel/kur.ps1 | iex
# Yeniden calistirmak guvenlidir: var olan depolara dokunmaz, yalniz eksikleri indirir.
$Kok = (Get-Location).Path
if (-not (Get-Command git -ErrorAction SilentlyContinue)) { Write-Host "HATA: git kurulu degil (yerel/README.md adim 2)"; return }

$Pencereler = [ordered]@{
  "Koordinator"      = @("ortak","admin-panel","parent-app","clinic-app","game-app")
  "Moyo-Ebeveyn"     = @("parent-app","ortak")
  "Moyo-Mercek"      = @("clinic-app","ortak")
  "Moyo-Oyun"        = @("game-app","ortak")
  "Marketing"        = @("ortak","marketing")
  "Oyun-Seslendirme" = @("ortak","marketing","game-app")
}
foreach ($p in $Pencereler.Keys) {
  Write-Host "== $p"
  $klasor = Join-Path $Kok $p
  New-Item -ItemType Directory -Force -Path $klasor | Out-Null
  foreach ($d in $Pencereler[$p]) {
    $hedef = Join-Path $klasor $d
    if (Test-Path (Join-Path $hedef ".git")) { Write-Host "   $d zaten var (dokunulmadi)" }
    else {
      Write-Host "   $d indiriliyor"
      git clone -q --filter=blob:none "https://github.com/amy60946/$d.git" $hedef
      if ($LASTEXITCODE -ne 0) { Write-Host "   HATA: $d indirilemedi (GitHub girisi: yerel/README.md adim 3)" }
    }
  }
  $sablon = Join-Path $klasor "ortak\yerel\pencere\$p.md"
  if (Test-Path $sablon) { Copy-Item $sablon (Join-Path $klasor "CLAUDE.md") -Force }
}
Write-Host ""
Write-Host "Bitti. Klasorler: $Kok"
Get-ChildItem -Directory $Kok | ForEach-Object { $_.Name }
