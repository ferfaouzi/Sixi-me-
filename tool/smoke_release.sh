#!/usr/bin/env bash
# Installe l'APK release sur l'émulateur, réseau coupé, et vérifie lancement, rotation et redémarrage.
set -euo pipefail
APK=$1 OUT=$2 PKG=tn.sixieme.petit_animateur
mkdir -p "$OUT"
adb uninstall $PKG >/dev/null 2>&1 || true
adb install -r "$APK"
adb shell cmd connectivity airplane-mode enable || true
adb shell settings put system accelerometer_rotation 0
adb logcat -c || { sleep 2; adb logcat -c || true; }  # capricieux sur Android 8
shot() {
  adb exec-out screencap -p > "$OUT/$1.png"
  # Vignette dans le journal : consultable même sans télécharger les fichiers.
  if command -v convert >/dev/null; then
    echo "VIGNETTE $1 $(convert "$OUT/$1.png" -resize 540x540 -quality 60 jpg:- | base64 -w0)"
  fi
}
alive() { adb shell pidof $PKG >/dev/null || { echo "ÉCHEC : application arrêtée ($1)"; adb logcat -d | tail -200; exit 1; }; echo "OK : $1"; }
adb shell am start -W -n $PKG/.MainActivity | tee "$OUT/lancement.txt"
sleep 12; alive "premier lancement hors ligne"; shot 1_accueil
adb shell settings put system user_rotation 1; sleep 4; alive "paysage"; shot 2_paysage
adb shell settings put system user_rotation 0; sleep 3; alive "portrait"
adb shell am force-stop $PKG
adb shell am start -W -n $PKG/.MainActivity; sleep 6; alive "redémarrage"; shot 3_redemarrage
adb shell input keyevent KEYCODE_HOME; sleep 2
adb shell am start -n $PKG/.MainActivity; sleep 3; alive "retour au premier plan"
if adb logcat -d | grep -E "Process: $PKG|E/flutter|E flutter|ANR in $PKG|DatabaseException|EXCEPTION CAUGHT"; then echo "ÉCHEC : erreurs dans le journal"; exit 1; fi
adb shell dumpsys package $PKG | grep -E "android.permission|versionName|minSdk" | tee "$OUT/permissions.txt"
if grep -q "android.permission.INTERNET" "$OUT/permissions.txt"; then echo "ÉCHEC : permission Internet présente"; exit 1; fi
echo "TOUT EST OK"
