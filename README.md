# Hogar Claro

App de finanzas compartidas del hogar (Flutter + Firebase). **Fase 1:** cuentas, hogares con roles e invitaciones, gastos compartidos / individuales / familiares con división automática, balances mensuales y acumulados, "quién le debe a quién", registro de pagos entre integrantes y panel con gráficos.

Arquitectura, modelo de datos y hoja de ruta: [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md).

## Requisitos

- Flutter 3.27 o superior (`flutter --version`)
- Node.js 22 y Firebase CLI (`npm i -g firebase-tools`, luego `firebase login`)
- Un proyecto de Firebase en plan **Blaze** (Cloud Functions lo requiere; el uso de un hogar típico queda dentro de la capa gratuita)

## Puesta en marcha

1. En la consola de Firebase, en tu proyecto:
   - **Authentication** → Método de acceso → habilitar *Correo electrónico/contraseña*.
   - **Firestore** → crear base de datos (modo producción, región `southamerica-east1`).
2. Desde la raíz del proyecto:

   ```powershell
   # Windows
   powershell -ExecutionPolicy Bypass -File tool\setup.ps1 -FirebaseProject TU-PROYECTO
   ```
   ```bash
   # macOS / Linux
   chmod +x tool/setup.sh && ./tool/setup.sh TU-PROYECTO
   ```

   El script genera las carpetas de plataforma, fija `minSdk 23`, conecta Firebase (`lib/firebase_options.dart`), instala dependencias y corre análisis y tests.
3. Publicar backend:

   ```bash
   firebase use TU-PROYECTO
   firebase deploy --only firestore,functions
   ```
   El deploy de funciones corre los tests de `functions/` antes de subir. El índice TTL de `_processedEvents.expireAt` se crea con `firestore.indexes.json`.
4. `flutter run`

### Probar sin tocar producción

```bash
cd functions && npm run serve    # emuladores de Auth, Firestore y Functions
```

## APK automática con GitHub Actions

Cada push a `main` compila la APK en GitHub (no hace falta tener Flutter instalado).

1. Subí el proyecto a un repositorio de GitHub (rama `main`).
2. En Firebase → Configuración del proyecto → **Agregar app → Android**, con el paquete
   `uy.hogarclaro.hogar_claro`. Descargá `google-services.json`.
3. En GitHub → **Settings → Secrets and variables → Actions → New repository secret**:
   - `GOOGLE_SERVICES_JSON`: pegá el contenido completo del archivo.
4. Pestaña **Actions → APK de Android → Run workflow** (o hacé un push).
5. Al terminar (unos 10 minutos), en la ejecución → **Artifacts** → `hogar-claro-apk-N`:
   - `app-arm64-v8a-release.apk`: la que sirve para casi todos los teléfonos actuales.
   - `app-release.apk`: universal (más pesada).

Para publicar una versión con descarga directa: `git tag v1.0.0 && git push --tags` crea un **Release** con la APK adjunta.

Sin más secretos, la APK se firma con la clave de depuración: sirve para instalar y probar, no para Google Play. Para firmar con tu clave de subida agregá también
`ANDROID_KEYSTORE_BASE64` (el `.jks` en base64: `base64 -w0 upload-keystore.jks`, o en PowerShell `[Convert]::ToBase64String([IO.File]::ReadAllBytes("upload-keystore.jks"))`),
`ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS` y `ANDROID_KEY_PASSWORD`.

Para instalarla en el teléfono: pasá el `.apk`, abrilo y aceptá "instalar apps de origen desconocido".

## Estructura

```
lib/
  app/            arranque, tema, router, providers (inyección de dependencias)
  core/           dinero, meses, errores, rutas de Firestore, widgets comunes
  features/
    auth/         registro, ingreso, recuperación y baja de cuenta
    household/    hogares, integrantes, roles, invitaciones
    expenses/     gastos, categorías, cálculo de partes
    balance/      motor de balances, pagos entre integrantes, gráficos
    dashboard/    resumen del mes
test/             tests del cálculo de partes, dinero y balances
functions/        Cloud Functions (TypeScript): membresía, agregados, baja de cuenta
firestore.rules   reglas de seguridad por rol
```

## Tests

```bash
flutter test               # Dart: división, parseo de importes, balances
cd functions && npm test   # TypeScript: validación, deltas, ejemplo de la especificación
```

## Publicar en Google Play

1. **Firma:** crear la clave de subida
   `keytool -genkey -v -keystore upload-keystore.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload`
   y configurar `android/key.properties` + `signingConfigs` en `android/app/build.gradle.kts` según la [guía oficial de Flutter](https://docs.flutter.dev/deployment/android#sign-the-app). Nunca subir la clave al repositorio (ya está en `.gitignore`).
2. **SHA-1/SHA-256** de la clave de subida y de *App signing* de Play Console → agregarlos en Firebase (Configuración del proyecto → tu app Android) y volver a correr `flutterfire configure`.
3. `flutter build appbundle --release` → subir `build/app/outputs/bundle/release/app-release.aab`.
4. Play Console:
   - **Política de privacidad** (URL pública) y **Seguridad de los datos**: la app guarda nombre, correo e información financiera ingresada por el usuario; cifrado en tránsito; el usuario puede eliminar su cuenta.
   - **Eliminación de cuenta:** disponible en la app (Hogar → Eliminar mi cuenta). Play también pide un enlace web para solicitarla.
   - Ícono y capturas: `flutter_launcher_icons` para el ícono adaptativo.
5. Recomendado antes de abrir al público: activar **App Check** (Play Integrity) y luego cambiar `enforceAppCheck` a `true` en `functions/src/households.ts`.

## Notas

- Moneda por hogar: UYU o USD.
- Los importes se guardan en centésimos (enteros); la app acepta "1.000", "1000,50" o "1.234,56".
- Un gasto se guarda al instante aunque no haya conexión; los balances se actualizan cuando sincroniza.
