#!/usr/bin/env python3
"""Configura la firma de release con android/key.properties (CI o local).

Reemplaza la firma de depuración que trae la plantilla de Flutter por una
configuración que lee la clave de subida desde android/key.properties.
"""
import re
import sys
from pathlib import Path

app = Path("android/app/build.gradle.kts")
text = app.read_text(encoding="utf-8")

if 'signingConfigs.getByName("upload")' in text:
    print("La firma de release ya estaba configurada.")
    sys.exit(0)

imports = "import java.io.FileInputStream\nimport java.util.Properties\n\n"

# En Kotlin DSL el bloque plugins {} va primero: los imports arriba y la
# lectura de key.properties justo antes de android {}.
loader = """val keystoreProperties = Properties().apply {
    val file = rootProject.file("key.properties")
    if (file.exists()) load(FileInputStream(file))
}

"""

signing = '''    signingConfigs {
        create("upload") {
            keyAlias = keystoreProperties["keyAlias"] as String?
            keyPassword = keystoreProperties["keyPassword"] as String?
            storeFile = (keystoreProperties["storeFile"] as String?)?.let { file(it) }
            storePassword = keystoreProperties["storePassword"] as String?
        }
    }

    buildTypes {'''

text = imports + text
text, n0 = re.subn(r"^android \{", loader + "android {", text, count=1, flags=re.M)
text, n1 = re.subn(r"    buildTypes \{", signing, text, count=1)
text, n2 = re.subn(
    r'signingConfig = signingConfigs\.getByName\("debug"\)',
    'signingConfig = signingConfigs.getByName("upload")',
    text,
    count=1,
)
if n0 == 0 or n1 == 0 or n2 == 0:
    print("::error::No se reconoció android/app/build.gradle.kts para configurar la firma.")
    sys.exit(1)

app.write_text(text, encoding="utf-8")
print("Firma de release configurada con la clave de subida.")
