#!/usr/bin/env bash
# Takes the store screenshots from a phone over USB, one screen at a time.
# Run from the repo root:  bash docs/store/capture.sh
# Needs adb and the app open on the phone, signed in, with demo businesses
# (cd backend && pnpm db:seed-demo).
set -euo pipefail
ADB="${ADB:-$HOME/Android/Sdk/platform-tools/adb}"
OUT="docs/store/screens/raw"
mkdir -p "$OUT"

# Android's System UI demo mode: full battery, full signal, 9:41, no
# notification icons, so the status bar looks the same on every shot.
# (source.android.com/docs/core/display/sysui-demo-mode)
"$ADB" shell settings put global sysui_demo_allowed 1
demo() { "$ADB" shell am broadcast -a com.android.systemui.demo -e command "$@" >/dev/null; }
demo enter
demo clock -e hhmm 0941
demo battery -e level 100 -e plugged false
demo network -e wifi show -e level 4 -e mobile show -e datatype none -e level 4
demo notifications -e visible false
trap 'demo exit' EXIT

shots=(
  "01_home|Home, scrolled to the top"
  "02_business|A business page with photos and services"
  "03_time|The 'Choose a time' sheet with a time picked"
  "04_pay|Review and pay, before paying"
  "05_bookings|The Bookings tab with an upcoming booking"
  "06_business_today|The business side: Today"
)
for s in "${shots[@]}"; do
  name="${s%%|*}"; what="${s#*|}"
  read -r -p "Open: ${what}. Press Enter to capture ${name}… " _
  "$ADB" exec-out screencap -p > "$OUT/${name}.png"
  echo "  saved $OUT/${name}.png"
done
echo "Done. Now run: python3 docs/design/tools/make_store_screens.py"
