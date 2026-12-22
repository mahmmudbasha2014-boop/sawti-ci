#!/bin/bash
set -e
ROOT="$(cd "$(dirname "$0")" && pwd)"
SDK="${ANDROID_HOME:-/tmp/sdk}"
# Use whatever the runner has: a pinned build-tools version that is not installed fails the build
# with "aapt2: No such file or directory" and reads like a source error.
BT=$(ls -d "$SDK"/build-tools/* 2>/dev/null | sort -V | tail -1)
PLATFORM=$(ls -d "$SDK"/platforms/android-*/android.jar 2>/dev/null | sort -V | tail -1)
[ -x "$BT/aapt2" ] || { echo "no aapt2 under $SDK/build-tools"; ls -l "$SDK/build-tools" 2>/dev/null; exit 1; }
[ -f "$PLATFORM" ] || { echo "no android.jar under $SDK/platforms"; ls -l "$SDK/platforms" 2>/dev/null; exit 1; }
echo "build-tools=$BT platform=$PLATFORM"
JAVA="${JAVA_HOME:-/tmp/jdk-17.0.13+11}/bin"
APP=$ROOT/app
OUT=$ROOT/build
JAR=$ROOT/libs/jump3r-min.jar
KS=$ROOT/sawti.jks

mkdir -p $ROOT/libs
if [ ! -f "$JAR" ]; then
  mkdir -p /tmp/j3 && cd /tmp/j3
  rm -rf de META-INF
  unzip -q -o /tmp/jump3r.jar 'de/sciss/jump3r/mp3/*' 'de/sciss/jump3r/mpg/*'
  /tmp/jdk-17.0.13+11/bin/jar cf "$JAR" de
  cd - >/dev/null
fi

rm -rf $OUT
mkdir -p $OUT/gen $OUT/classes $OUT/dex

echo "== aapt2 compile"
$BT/aapt2 compile --dir $APP/res -o $OUT/res.zip

echo "== aapt2 link"
$BT/aapt2 link -o $OUT/base.apk -I $PLATFORM \
  --manifest $APP/AndroidManifest.xml \
  -A $APP/assets --auto-add-overlay $OUT/res.zip \
  --java $OUT/gen \
  --min-sdk-version 24 --target-sdk-version 33 \
  --version-code 14 --version-name 2.2.1

echo "== javac"
find $OUT/gen -name "*.java" > $OUT/sources.txt
find $APP/src -name "*.java" >> $OUT/sources.txt
$JAVA/javac -nowarn -encoding UTF-8 -source 8 -target 8 -bootclasspath $PLATFORM -classpath "$JAR" \
  -d $OUT/classes @$OUT/sources.txt > $OUT/javac.log 2>&1 || { grep -v "bootstrap class path" $OUT/javac.log | head -30; exit 1; }

echo "== d8"
$BT/d8 --lib $PLATFORM --min-api 24 --release --output $OUT/dex \
  $(find $OUT/classes -name "*.class") "$JAR" 2>&1 | tail -5

echo "== package"
cp $OUT/base.apk $OUT/app-unsigned.apk
cd $OUT/dex && zip -q -X $OUT/app-unsigned.apk classes.dex && cd - >/dev/null

echo "== align + sign"
$BT/zipalign -f 4 $OUT/app-unsigned.apk $OUT/app-aligned.apk
# The release key is the project's own key, kept encrypted in keys/sawti-release.jks.enc and unlocked
# with SAWTI_KS_PASS. There is no throwaway fallback: an APK signed with a fresh key can never update
# an installed copy, which is exactly what happened to 2.1.
ENC=$ROOT/keys/sawti-release.jks.enc
if [ -z "${SAWTI_KS_PASS:-}" ]; then
  echo "SAWTI_KS_PASS is not set: the release key cannot be unlocked, so this build stops here."
  exit 1
fi
if [ ! -f "$KS" ]; then
  openssl enc -d -aes-256-cbc -pbkdf2 -iter 200000 -in "$ENC" -out "$KS" -pass env:SAWTI_KS_PASS || {
    echo "could not decrypt $ENC with SAWTI_KS_PASS"; exit 1; }
fi
PASS="$SAWTI_KS_PASS"
$BT/apksigner sign --ks "$KS" --ks-pass "pass:$PASS" --key-pass "pass:$PASS" \
  --out $ROOT/build/sawti-2.2.1.apk $OUT/app-aligned.apk

echo "== verify"
$BT/apksigner verify --print-certs $ROOT/build/sawti-2.2.1.apk | head -3
ls -lh $ROOT/build/sawti-2.2.1.apk
