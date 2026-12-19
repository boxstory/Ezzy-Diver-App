#!/usr/bin/env bash
# Creates the android/ and ios/ folders and adds the permissions the app needs
# (gap B14). Safe to run more than once.
set -euo pipefail
cd "$(dirname "$0")/.."

if [ ! -d android ] || [ ! -d ios ]; then
  flutter create . --project-name ezzy_delivery --org com.ezzy --platforms=android,ios
fi
# flutter create adds a sample test for a counter app that does not exist here.
rm -f test/widget_test.dart

python3 - <<'PY'
import re, pathlib

# ---------- Android ----------
m = pathlib.Path("android/app/src/main/AndroidManifest.xml")
x = m.read_text()
perms = [
    "android.permission.INTERNET",
    "android.permission.ACCESS_FINE_LOCATION",
    "android.permission.ACCESS_COARSE_LOCATION",
    "android.permission.POST_NOTIFICATIONS",
]
for p in perms:
    if p not in x:
        x = x.replace("<application", f'<uses-permission android:name="{p}"/>\n    <application', 1)
if "android.intent.action.DIAL" not in x:
    intents = """
        <intent><action android:name="android.intent.action.DIAL"/><data android:scheme="tel"/></intent>
        <intent><action android:name="android.intent.action.VIEW"/><data android:scheme="https"/></intent>"""
    if "<queries>" in x:
        x = x.replace("<queries>", "<queries>" + intents, 1)
    else:
        x = x.replace("</manifest>", "    <queries>" + intents + "\n    </queries>\n</manifest>", 1)
m.write_text(x)

# minSdk: Flutter's default (21 or higher) already covers every plugin used here.

# ---------- iOS ----------
p = pathlib.Path("ios/Runner/Info.plist")
x = p.read_text()
entries = {
    "NSCameraUsageDescription": "EZZY needs the camera to take proof-of-delivery photos.",
    "NSPhotoLibraryUsageDescription": "EZZY needs your photos to attach proof of delivery.",
    "NSLocationWhenInUseUsageDescription": "EZZY shares your location with dispatch while you are on duty.",
}
add = ""
for k, v in entries.items():
    if k not in x:
        add += f"\t<key>{k}</key>\n\t<string>{v}</string>\n"
if "LSApplicationQueriesSchemes" not in x:
    add += "\t<key>LSApplicationQueriesSchemes</key>\n\t<array>\n\t\t<string>tel</string>\n\t\t<string>https</string>\n\t</array>\n"
if add:
    i = x.rfind("</dict>")
    x = x[:i] + add + x[i:]
    p.write_text(x)
print("Platform setup done.")
PY

# iOS deployment target 13+ for Firebase
if [ -f ios/Podfile ]; then
  sed -i.bak "s/^# platform :ios, .*/platform :ios, '13.0'/" ios/Podfile && rm -f ios/Podfile.bak
fi
