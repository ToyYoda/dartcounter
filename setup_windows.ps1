# Einmalig ausführen im Projektordner (PowerShell):
#   powershell -ExecutionPolicy Bypass -File .\setup_windows.ps1
# Voraussetzung: Flutter SDK installiert und im PATH (flutter doctor).
$ErrorActionPreference = "Stop"
flutter create --project-name dartcounter --org de.dartcounter --platforms=windows,android .
flutter pub get
flutter test
flutter build windows --release
Write-Host "Fertig: build\windows\x64\runner\Release\dartcounter.exe"
