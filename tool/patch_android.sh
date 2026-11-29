#!/usr/bin/env bash
# Patches the generated android/ project (created by `flutter create`) for
# biometrics, notifications, internet and a branded app name.
set -eu

# Default template test references MyApp, which does not exist here.
rm -f test/widget_test.dart

MANIFEST=android/app/src/main/AndroidManifest.xml

if ! grep -q 'USE_BIOMETRIC' "$MANIFEST"; then
  sed -i 's#<application#<uses-permission android:name="android.permission.INTERNET"/>\n    <uses-permission android:name="android.permission.USE_BIOMETRIC"/>\n    <uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>\n    <application#' "$MANIFEST"
fi
sed -i 's#android:label="[^"]*"#android:label="Acuyet"#' "$MANIFEST"

# local_auth requires FragmentActivity
KT=$(find android/app/src/main -name 'MainActivity.kt' | head -n1 || true)
if [ -n "$KT" ]; then
  sed -i 's#FlutterActivity#FlutterFragmentActivity#g' "$KT"
fi

# Core library desugaring for flutter_local_notifications
if [ -f android/app/build.gradle.kts ]; then
  GRADLE=android/app/build.gradle.kts
  if ! grep -qi 'CoreLibraryDesugaringEnabled' "$GRADLE"; then
    sed -i 's#compileOptions {#compileOptions {\n        isCoreLibraryDesugaringEnabled = true#' "$GRADLE"
  fi
  if ! grep -q 'desugar_jdk_libs' "$GRADLE"; then
    printf '\ndependencies {\n    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.0.4")\n}\n' >> "$GRADLE"
  fi
elif [ -f android/app/build.gradle ]; then
  GRADLE=android/app/build.gradle
  if ! grep -qi 'CoreLibraryDesugaringEnabled' "$GRADLE"; then
    sed -i 's#compileOptions {#compileOptions {\n        coreLibraryDesugaringEnabled true#' "$GRADLE"
  fi
  if ! grep -q 'desugar_jdk_libs' "$GRADLE"; then
    printf '\ndependencies {\n    coreLibraryDesugaring "com.android.tools:desugar_jdk_libs:2.0.4"\n}\n' >> "$GRADLE"
  fi
else
  echo "No app gradle file found" >&2
  exit 1
fi

echo "Android project patched."
