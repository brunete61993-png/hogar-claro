# Hogar Claro

App para llevar las cuentas de la casa entre dos personas (Flutter + Firebase): gastos compartidos, individuales y familiares con división automática, quién compró y quién pagó, balance del mes, "quién le debe a quién", pagos entre ustedes y gráficos.

No usa Cloud Functions: funciona con el plan gratuito de Firebase (Spark), sin tarjeta.

## Configuración de Firebase (una sola vez)

Proyecto: `hogar-300a1`.

1. **Activar el ingreso con correo**
   Authentication → Método de acceso → *Correo electrónico/contraseña* → Habilitar.
2. **Crear las dos cuentas**
   Authentication → Usuarios → *Agregar usuario*: correo y contraseña de cada uno.
3. **Desactivar el registro público** (para que nadie más pueda crearse cuenta)
   Authentication → Configuración → Acciones del usuario → desmarcar *Habilitar creación (registro)* → Guardar.
4. **Crear la base de datos**
   Firestore Database → *Crear base de datos* → cualquier ubicación (p. ej. `southamerica-east1`) → modo producción.
5. **Publicar las reglas de seguridad**
   Firestore Database → pestaña *Reglas* → borrar lo que hay → pegar el contenido de [`firestore.rules`](firestore.rules) → *Publicar*.

La primera vez que cada uno entra, la app le pide el nombre con el que lo ve el otro.

## APK automática (GitHub Actions)

Cada push a `main` compila la APK y la publica en **Releases** del repositorio, lista para descargar desde el celular:

- `app-arm64-v8a-release.apk`: la indicada para casi todos los Android actuales.
- `app-release.apk`: universal.

Requiere el secreto `GOOGLE_SERVICES_JSON` (contenido de `google-services.json` de la app Android `uy.hogarclaro.hogar_claro` en Firebase). La APK va firmada con clave de depuración: sirve para instalarla directo, no para Google Play.

## Desarrollo local (opcional)

```bash
flutter create --org uy.hogarclaro --project-name hogar_claro --platforms android .
rm test/widget_test.dart
dart pub global activate flutterfire_cli
flutterfire configure --project=hogar-300a1 --platforms=android
flutter run
flutter test
```

## Estructura

```
lib/
  app/          arranque, tema, rutas, providers
  core/         dinero (centésimos), meses, errores, widgets comunes
  features/
    auth/       ingreso, recuperar y cambiar contraseña
    members/    perfil (nombre visible) de cada integrante
    expenses/   gastos, categorías, cálculo de partes
    balance/    totales mensuales, saldo acumulado, pagos, gráficos
    dashboard/  resumen del mes
    settings/   cuenta e integrantes
test/           división, dinero, balances y totales
tool/ci/        preparación de Android en GitHub Actions
```

Detalles de diseño en [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md).
