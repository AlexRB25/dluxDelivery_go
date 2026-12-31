#!/usr/bin/env bash
# Compila Dlux Go (com.dluxgo.users) para las tiendas en esta PC: AAB (Google Play) y APK (instalar directo),
# firmados con la llave de AppHive de C:\Users\AlexR\Llaves\Dlux (la contraseña se lee de contrasenas.txt; no se imprime).
# Las llaves de Supabase salen de K-odi (asistente-pc/datos/claves/dlux.env).
#   tools/compilar.sh ["qué trae"]
# versionCode y versión: los de app.json (súbelos antes de cada compilación).
# PRUEBA=1 compila sin llaves de Supabase solo para revisar que compila (la app saldría "no configurada"); no va a tiendas.
# SIN_PREBUILD=1 reusa la carpeta android/ de la compilación anterior (tras un fallo de Gradle).
set -euo pipefail
cd "$(dirname "$0")/.."

PACKAGE=com.dluxgo.users
PREFIJO=DluxGo
NOTE="${1:-}"
LLAVES="/c/Users/AlexR/Llaves/Dlux"
P12="$LLAVES/$PACKAGE.p12"
DEST="/c/Users/AlexR/OneDrive/Documentos/Proyectos/apps/Dlux/apks"
[ "${PRUEBA:-0}" = 1 ] && DEST="${TMPDIR:-/tmp}/dlux-prueba"
SDK="${ANDROID_HOME:-/c/Users/AlexR/AppData/Local/Android/Sdk}"
APKSIGNER="$(ls -d "$SDK"/build-tools/*/ | sort -V | tail -1)apksigner.bat"
[ -f "$P12" ] || { echo "Falta la llave $P12"; exit 1; }
mkdir -p "$DEST"

# Contraseña y alias del bloque «== <paquete> …» de contrasenas.txt
llave() { python -c 'import re,sys
t=open(r"C:\Users\AlexR\Llaves\Dlux\contrasenas.txt",encoding="utf-8-sig").read()
for b in re.split(r"^==\s*",t,flags=re.M)[1:]:
  if b.split()[0]==sys.argv[1]:
    v=[l.split(":",1)[1].strip() for l in b.splitlines()[1:] if ":" in l]
    print(v[int(sys.argv[2])])' "$PACKAGE" "$1"; }
KS_PASS=$(llave 0); KS_ALIAS=$(llave 1)
[ -n "$KS_PASS" ] && [ -n "$KS_ALIAS" ] || { echo "No encontré la contraseña de $PACKAGE en contrasenas.txt"; exit 1; }
export KS_PASS

clave() { python -c 'import sys; sys.path.insert(0, r"C:\Users\AlexR\source\asistente-pc"); import claves; print(claves.leer("dlux").get(sys.argv[1], ""))' "$1"; }
export EXPO_PUBLIC_SUPABASE_URL=$(clave SUPABASE_URL)
export EXPO_PUBLIC_SUPABASE_PUBLISHABLE_KEY=$(clave SUPABASE_PUBLISHABLE_KEY)
export EXPO_PUBLIC_DELIVERY_URL=$(clave DELIVERY_URL); [ -n "$EXPO_PUBLIC_DELIVERY_URL" ] || export EXPO_PUBLIC_DELIVERY_URL=https://dlux-delivery-demo.vercel.app
if [ -z "$EXPO_PUBLIC_SUPABASE_URL" ] || [ -z "$EXPO_PUBLIC_SUPABASE_PUBLISHABLE_KEY" ]; then
  [ "${PRUEBA:-0}" = 1 ] || { echo "Faltan SUPABASE_URL y SUPABASE_PUBLISHABLE_KEY en K-odi (Dlux → 🔑 CLAVES)"; exit 1; }
  echo "PRUEBA: sin llaves de Supabase (no subir a tiendas)"
fi

VERSION=$(node -p 'require("./app.json").expo.version')
VERSION_CODE=$(node -p 'require("./app.json").expo.android.versionCode')
NAME=$(node -p 'require("./app.json").expo.name')
echo "$NAME $VERSION (versionCode $VERSION_CODE, $PACKAGE)"

# No usar «gradlew --stop»: detiene también las compilaciones de otros proyectos de esta PC.
# Se espera a que no haya otra compilación de Android corriendo (comparten Gradle y la PC no da para dos).
otra_compilacion() {
  local yo; yo=$(cat /proc/$$/winpid 2>/dev/null || echo 0)
  local padre; padre=$(cat /proc/$PPID/winpid 2>/dev/null || echo 0)
  powershell -NoProfile -Command "\$o = Get-CimInstance Win32_Process | Where-Object { \$_.ProcessId -ne \$PID -and \$_.ProcessId -ne $yo -and \$_.ProcessId -ne $padre -and \$_.ParentProcessId -ne $yo -and \$_.CommandLine -match 'gradlew|GradleWrapperMain' -and \$_.CommandLine -notmatch 'dlux' }; if (\$o) { \$o | ForEach-Object { Write-Host ('  ocupado por: ' + \$_.CommandLine.Substring(0, [Math]::Min(90, \$_.CommandLine.Length))) }; exit 0 } else { exit 1 }"
}
while otra_compilacion; do
  echo "Esperando a que termine otra compilación de Android… ($(date +%H:%M))"; sleep 300
done
if [ "${SIN_PREBUILD:-0}" != 1 ]; then
  npx expo prebuild --platform android --clean --no-install
fi
grep -q "applicationId '$PACKAGE'" android/app/build.gradle || { echo "android/ no quedó con $PACKAGE"; exit 1; }

(cd android && ./gradlew bundleRelease assembleRelease -q --no-daemon --max-workers=2 -Pkotlin.compiler.execution.strategy=in-process \
  -PreactNativeArchitectures=arm64-v8a,armeabi-v7a -Pandroid.aapt2.daemonTimeoutMs=1800000 \
  "-Dorg.gradle.jvmargs=-Xmx4096m -XX:MaxMetaspaceSize=1024m")

BASE="${PREFIJO}_v${VERSION}_${VERSION_CODE}_$(date +%F)"
AAB="$DEST/$BASE.aab"; APK="$DEST/$BASE.apk"

# Gradle firma con la llave de depuración: se quita esa firma y se firma con la de la tienda.
python -c 'import sys,zipfile
src,dst=sys.argv[1:]
with zipfile.ZipFile(src) as a, zipfile.ZipFile(dst,"w",zipfile.ZIP_DEFLATED) as b:
  for i in a.infolist():
    n=i.filename
    if n.startswith("META-INF/") and (n.endswith((".SF",".RSA",".DSA",".EC")) or n=="META-INF/MANIFEST.MF"): continue
    b.writestr(i,a.read(n))' android/app/build/outputs/bundle/release/app-release.aab "$AAB"
jarsigner -sigalg SHA256withRSA -digestalg SHA-256 -storetype PKCS12 -keystore "$P12" -storepass:env KS_PASS "$AAB" "$KS_ALIAS" >/dev/null
jarsigner -verify "$AAB" | grep -q "jar verified" || { echo "El AAB no quedó firmado"; exit 1; }

"$APKSIGNER" sign --ks "$P12" --ks-type PKCS12 --ks-pass env:KS_PASS --ks-key-alias "$KS_ALIAS" --key-pass env:KS_PASS \
  --out "$APK" android/app/build/outputs/apk/release/app-release.apk
"$APKSIGNER" verify "$APK" || { echo "El APK no quedó firmado"; exit 1; }
rm -f "$APK.idsig"

if [ "${PRUEBA:-0}" != 1 ]; then
  [ -f "$DEST/LEEME.md" ] || printf '# Compilaciones de Dlux\n\nHechas con `tools/compilar.sh` de cada repo (source/dlux/delivery, go, driver). El `.aab` se sube a Google Play; el `.apk` se instala directo. Firmadas con las llaves de AppHive de `C:\\Users\\AlexR\\Llaves\\Dlux`.\n\n| App | Versión | versionCode | Fecha | Archivos | Qué trae |\n|---|---|---|---|---|---|\n' > "$DEST/LEEME.md"
  printf '| %s | %s | %s | %s | %s.aab / .apk | %s |\n' "$NAME" "$VERSION" "$VERSION_CODE" "$(date +%F)" "$BASE" "${NOTE:-}" >> "$DEST/LEEME.md"
fi
echo "Listo: $AAB"
echo "       $APK"
