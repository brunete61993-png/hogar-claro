# Configuración inicial en Windows (PowerShell). Ejecutar desde la raíz:
#   powershell -ExecutionPolicy Bypass -File tool\setup.ps1 -FirebaseProject mi-proyecto-id
param(
  [Parameter(Mandatory = $true)][string]$FirebaseProject
)
$ErrorActionPreference = "Stop"

Write-Host "1/6 Generando carpetas de plataforma (no pisa lib/ ni test/)..."
flutter create --org uy.hogarclaro --project-name hogar_claro --platforms android,ios,web,windows .
Remove-Item -ErrorAction SilentlyContinue test\widget_test.dart

Write-Host "2/6 Ajustando Android (minSdk 23 y nombre visible)..."
$gradle = "android\app\build.gradle.kts"
if (Test-Path $gradle) {
  (Get-Content $gradle) -replace 'minSdk = flutter\.minSdkVersion', 'minSdk = 23' | Set-Content $gradle
} else {
  $gradle = "android\app\build.gradle"
  (Get-Content $gradle) -replace 'minSdkVersion flutter\.minSdkVersion', 'minSdkVersion 23' | Set-Content $gradle
}
$manifest = "android\app\src\main\AndroidManifest.xml"
(Get-Content $manifest) -replace 'android:label="hogar_claro"', 'android:label="Hogar Claro"' | Set-Content $manifest

Write-Host "3/6 Dependencias..."
flutter pub get

Write-Host "4/6 Conectando con Firebase (genera lib/firebase_options.dart)..."
dart pub global activate flutterfire_cli
flutterfire configure --project=$FirebaseProject --platforms=android,ios,web,windows --yes

Write-Host "5/6 Instalando dependencias de Cloud Functions..."
Push-Location functions
npm ci
Pop-Location

Write-Host "6/6 Verificando..."
flutter analyze
flutter test

Write-Host ""
Write-Host "Listo. Para publicar reglas, índices y funciones:"
Write-Host "  firebase use $FirebaseProject"
Write-Host "  firebase deploy --only firestore,functions"
