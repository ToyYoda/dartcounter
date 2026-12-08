# Baut die Web-Version und legt sie für GitHub Pages nach docs/app/.
# Aufruf im Repo-Ordner:  powershell -ExecutionPolicy Bypass -File build_web.ps1
$ErrorActionPreference = 'Stop'
flutter pub get
flutter build web --release --base-href /dartcounter/app/ --no-web-resources-cdn
if (Test-Path docs/app) { Remove-Item -Recurse -Force docs/app }
Copy-Item -Recurse build/web docs/app
Write-Host 'Fertig: docs/app aktualisiert. Committen und pushen, dann ist sie unter https://toyyoda.github.io/dartcounter/app/ online.'
