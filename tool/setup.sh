#!/usr/bin/env bash
# Configuración inicial en macOS / Linux. Ejecutar desde la raíz:
#   ./tool/setup.sh mi-proyecto-id
set -euo pipefail
PROJECT="${1:?Uso: ./tool/setup.sh <id-del-proyecto-firebase>}"

echo "1/6 Generando carpetas de plataforma (no pisa lib/ ni test/)..."
flutter create --org uy.hogarclaro --project-name hogar_claro --platforms android,ios,web,windows .
rm -f test/widget_test.dart

echo "2/6 Ajustando Android (minSdk 23 y nombre visible)..."
if [ -f android/app/build.gradle.kts ]; then
  sed -i.bak 's/minSdk = flutter\.minSdkVersion/minSdk = 23/' android/app/build.gradle.kts
else
  sed -i.bak 's/minSdkVersion flutter\.minSdkVersion/minSdkVersion 23/' android/app/build.gradle
fi
sed -i.bak 's/android:label="hogar_claro"/android:label="Hogar Claro"/' android/app/src/main/AndroidManifest.xml
find android -name '*.bak' -delete

echo "3/6 Dependencias..."
flutter pub get

echo "4/6 Conectando con Firebase (genera lib/firebase_options.dart)..."
dart pub global activate flutterfire_cli
flutterfire configure --project="$PROJECT" --platforms=android,ios,web,windows --yes

echo "5/6 Instalando dependencias de Cloud Functions..."
(cd functions && npm ci)

echo "6/6 Verificando..."
flutter analyze
flutter test

echo
echo "Listo. Para publicar reglas, índices y funciones:"
echo "  firebase use $PROJECT && firebase deploy --only firestore,functions"
