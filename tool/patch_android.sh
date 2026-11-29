#!/usr/bin/env bash
# Patches the generated android/ project (created by `flutter create`) for
# biometrics, notifications, internet and a branded app name.
set -euo pipefail

MANIFEST=android/app/src/main/AndroidManifest.xml

if ! grep -q 'USE_BIOMETRIC' "$MANIFEST"; then
  sed -i 's#<application#<uses-permission android:name="android.permission.INTERNET"/>\n    <uses-permission android:name="android.permission.USE_BIOMETRIC"/>\n    <uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>\n    <application#' "$MANIFEST"
fi
sed -i 's#android:label="[^"]*"#android:label="Acuyet"#' "$MANIFEST"

# local_auth requires FragmentActivity
KT=$(find android/app/src/main -name MainActivity.kt | head -n1)
if [ -n "$KT" ]; then
  sed -i 's#FlutterActivity#FlutterFragmentActivity#g' "$KT"
fi

# Core library desugaring for flutter_local_notifications
GRADLE=$(ls android/app/build.gradle android/app/build.gradle.kts 2>/dev/null | head -n1)
if [[ "$GRADLE" == *.kts ]]; then
  grep -q coreLibraryDesugaringEnabled "$GRADLE" || \
    sed -i 's#compileOptions {#compileOptions {\n        isCoreLibraryDesugaringEnabled = true#' "$GRADLE"
  grep -q desugar_jdk_libs "$GRADLE" || \
    printf '\ndependencies {\n    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.0.4")\n}\n' >> "$GRADLE"
else
  grep -q coreLibraryDesugaringEnabled "$GRADLE" || \
    sed -i 's#compileOptions {#compileOptions {\n        coreLibraryDesugaringEnabled true#' "$GRADLE"
  grep -q desugar_jdk_libs "$GRADLE" || \
    printf '\ndependencies {\n    coreLibraryDesugaring "com.android.tools:desugar_jdk_libs:2.0.4"\n}\n' >> "$GRADLE"
fi
