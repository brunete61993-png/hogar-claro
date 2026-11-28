#!/usr/bin/env python3
"""Prepara el proyecto Android en CI, después de `flutter create`.

Hace lo mismo que `flutterfire configure` en una máquina local, pero sin
necesitar credenciales de Firebase en el runner:

1. Escribe android/app/google-services.json desde la variable de entorno
   GOOGLE_SERVICES_JSON (secreto del repositorio), salvo que ya exista.
2. Genera lib/firebase_options.dart a partir de ese archivo si no existe.
3. Agrega los plugins de Gradle de Google Services y Crashlytics.
4. Fija minSdk 23 (requerido por firebase_auth) y el nombre visible.

Uso: python3 tool/ci/prepare_android.py <applicationId>
"""
import json
import os
import re
import sys
from pathlib import Path

GOOGLE_SERVICES_VERSION = "4.4.2"
CRASHLYTICS_VERSION = "3.0.3"
KOTLIN_VERSION = "2.1.0"
APP_LABEL = "Hogar Claro"


def fail(message: str) -> None:
    print(f"::error::{message}")
    sys.exit(1)


def write_google_services() -> dict:
    target = Path("android/app/google-services.json")
    if not target.exists():
        raw = os.environ.get("GOOGLE_SERVICES_JSON", "").strip()
        if not raw:
            fail(
                "Falta el secreto GOOGLE_SERVICES_JSON. Descargá google-services.json "
                "desde la consola de Firebase y pegalo como secreto del repositorio "
                "(Settings → Secrets and variables → Actions)."
            )
        target.write_text(raw, encoding="utf-8")
    try:
        return json.loads(target.read_text(encoding="utf-8"))
    except json.JSONDecodeError as e:
        fail(f"google-services.json no es un JSON válido: {e}")
    return {}


def android_client(config: dict, application_id: str) -> dict:
    for client in config.get("client", []):
        info = client.get("client_info", {}).get("android_client_info", {})
        if info.get("package_name") == application_id:
            return client
    found = [
        c.get("client_info", {}).get("android_client_info", {}).get("package_name")
        for c in config.get("client", [])
    ]
    fail(
        f"google-services.json no tiene una app Android con el paquete "
        f"'{application_id}' (tiene: {found}). En Firebase, agregá una app "
        f"Android con ese nombre de paquete y descargá el archivo de nuevo."
    )
    return {}


def write_firebase_options(config: dict, client: dict) -> None:
    target = Path("lib/firebase_options.dart")
    if target.exists():
        print("lib/firebase_options.dart ya existe; se usa tal cual.")
        return
    project = config["project_info"]
    values = {
        "apiKey": client["api_key"][0]["current_key"],
        "appId": client["client_info"]["mobilesdk_app_id"],
        "messagingSenderId": project["project_number"],
        "projectId": project["project_id"],
        "storageBucket": project.get("storage_bucket", ""),
    }
    fields = "\n".join(f"    {k}: '{v}'," for k, v in values.items())
    target.write_text(
        f"""// GENERADO EN CI por tool/ci/prepare_android.py — no editar.
// ignore_for_file: type=lint
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

class DefaultFirebaseOptions {{
  static FirebaseOptions get currentPlatform {{
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {{
      return android;
    }}
    throw UnsupportedError(
      'Esta compilación solo incluye la configuración de Android. '
      'Corré `flutterfire configure` para otras plataformas.',
    );
  }}

  static const FirebaseOptions android = FirebaseOptions(
{fields}
  );
}}
""",
        encoding="utf-8",
    )
    print("lib/firebase_options.dart generado.")


def patch(path: Path, pattern: str, replacement: str, *, required: bool = True) -> None:
    text = path.read_text(encoding="utf-8")
    if replacement in text:
        return
    new, count = re.subn(pattern, replacement, text, count=1)
    if count == 0 and required:
        fail(f"No se pudo modificar {path} (patrón: {pattern}).")
    path.write_text(new, encoding="utf-8")


def patch_gradle() -> None:
    settings = Path("android/settings.gradle.kts")
    app = Path("android/app/build.gradle.kts")
    if not settings.exists() or not app.exists():
        fail("Se esperaba Gradle en Kotlin (build.gradle.kts). Actualizá Flutter a 3.29 o superior.")

    settings_text = settings.read_text(encoding="utf-8")
    additions = []
    if "com.google.gms.google-services" not in settings_text:
        additions.append(
            f'    id("com.google.gms.google-services") version "{GOOGLE_SERVICES_VERSION}" apply false'
        )
    if "com.google.firebase.crashlytics" not in settings_text:
        additions.append(
            f'    id("com.google.firebase.crashlytics") version "{CRASHLYTICS_VERSION}" apply false'
        )
    # Los SDK de Firebase para Android se compilan con Kotlin 2.x; con la
    # versión 1.8 que trae la plantilla de Flutter la compilación falla.
    settings_text = re.sub(
        r'(id\("org\.jetbrains\.kotlin\.android"\) version )"1\.[^"]+"',
        r'\1"' + KOTLIN_VERSION + '"',
        settings_text,
    )
    settings.write_text(settings_text, encoding="utf-8")
    if additions:
        patch(
            settings,
            r'(id\("dev\.flutter\.flutter-plugin-loader"\)[^\n]*\n)',
            r"\1" + "\n".join(additions) + "\n",
        )

    app_text = app.read_text(encoding="utf-8")
    app_additions = []
    if 'id("com.google.gms.google-services")' not in app_text:
        app_additions.append('    id("com.google.gms.google-services")')
    if 'id("com.google.firebase.crashlytics")' not in app_text:
        app_additions.append('    id("com.google.firebase.crashlytics")')
    if app_additions:
        patch(
            app,
            r'(id\("dev\.flutter\.flutter-gradle-plugin"\)\n)',
            r"\1" + "\n".join(app_additions) + "\n",
        )
    patch(app, r"minSdk = flutter\.minSdkVersion", "minSdk = 23", required=False)

    manifest = Path("android/app/src/main/AndroidManifest.xml")
    patch(manifest, r'android:label="[^"]*"', f'android:label="{APP_LABEL}"')


def main() -> None:
    if len(sys.argv) != 2:
        fail("Uso: prepare_android.py <applicationId>")
    application_id = sys.argv[1]
    config = write_google_services()
    client = android_client(config, application_id)
    write_firebase_options(config, client)
    patch_gradle()
    print("Proyecto Android listo para compilar.")


if __name__ == "__main__":
    main()
