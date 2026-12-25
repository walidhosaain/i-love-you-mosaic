#!/usr/bin/env bash
# Manual Android build: aapt2 -> javac -> d8 -> zipalign -> apksigner
# I Love You Mosaic v1.0 · Created by Walid Hossain · Instagram @phobifez
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT="$PWD"
export JAVA_HOME="${JAVA_HOME:-$HOME/tools/jdk17}"
export PATH="$JAVA_HOME/bin:$PATH"
SDK="${ANDROID_SDK:-$HOME/android-sdk}"
BT="$SDK/build-tools/35.0.0"
[ -x "$BT/d8" ] || BT="$SDK/build-tools/34.0.0"
ANDROID_JAR="$SDK/platforms/android-34/android.jar"
WORK="$ROOT/build/work"
rm -rf "$WORK"
mkdir -p "$WORK/classes" "$WORK/dex"

# Refresh bundled page from the site root so the APK matches the live site.
cp "$ROOT/index.html" android/app/src/main/assets/index.html

"$BT/aapt2" compile --dir android/app/src/main/res -o "$WORK/res.zip"
"$BT/aapt2" link -o "$WORK/unsigned.apk" -I "$ANDROID_JAR" \
  --manifest android/app/src/main/AndroidManifest.xml \
  -A android/app/src/main/assets \
  --min-sdk-version 26 --target-sdk-version 34 \
  "$WORK/res.zip"

find android/app/src/main/java -name '*.java' > "$WORK/sources.txt"
"$JAVA_HOME/bin/javac" -encoding UTF-8 -source 17 -target 17 -cp "$ANDROID_JAR" \
  -d "$WORK/classes" @"$WORK/sources.txt"

"$BT/d8" --lib "$ANDROID_JAR" --min-api 26 --output "$WORK/dex" \
  $(find "$WORK/classes" -name '*.class')

cd "$WORK/dex" && zip -q ../unsigned.apk classes*.dex && cd "$ROOT"
"$BT/zipalign" -f 4 "$WORK/unsigned.apk" "$WORK/aligned.apk"

# Signing: new keystore for this app, kept local in build/signer (gitignored).
SIGNER="$ROOT/build/signer"
mkdir -p "$SIGNER"
if [ ! -f "$SIGNER/iloveyoumosaic.keystore" ]; then
  PASS="$(head -c 24 /dev/urandom | base64 | tr -dc 'A-Za-z0-9' | head -c 24)"
  printf '%s' "$PASS" > "$SIGNER/pass.txt"
  chmod 600 "$SIGNER/pass.txt"
  "$JAVA_HOME/bin/keytool" -genkeypair -keystore "$SIGNER/iloveyoumosaic.keystore" \
    -alias iloveyoumosaic -keyalg RSA -keysize 2048 -validity 10000 \
    -storepass "$PASS" -keypass "$PASS" \
    -dname "CN=Walid Hossain, O=I Love You Mosaic, C=BD" >/dev/null 2>&1
fi
PASS="$(cat "$SIGNER/pass.txt")"
OUT="$ROOT/I Love You Mosaic v1.0.apk"
"$BT/apksigner" sign --ks "$SIGNER/iloveyoumosaic.keystore" \
  --ks-pass "pass:$PASS" --key-pass "pass:$PASS" \
  --v1-signing-enabled true --v2-signing-enabled true --v3-signing-enabled true \
  --out "$OUT" "$WORK/aligned.apk"
"$BT/apksigner" verify --verbose --min-sdk-version 21 "$OUT"
"$BT/zipalign" -c -v 4 "$OUT" | tail -2
"$BT/aapt2" dump badging "$OUT" | head -5
ls -la "$OUT"
sha256sum "$OUT"
