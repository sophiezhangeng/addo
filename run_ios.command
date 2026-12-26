#!/bin/zsh -l
# Boots an iPhone simulator and runs Numbers Round on it.
# Output is also saved to run_ios.log in this folder.
export PATH="/opt/homebrew/bin:$PATH"
cd "$(dirname "$0")"

echo "== Finding an iPhone simulator..."
# Prefer a regular iPhone 17 on the newest iOS; skip foldables like iPhone Duo.
LIST=$(xcrun simctl list devices available)
LINE=$(echo "$LIST" | awk '/^-- /{ios=($2=="iOS"); if(ios) sec=$0} ios && /iPhone 17 \(/ {pick=sec " " $0} END{print pick}')
[ -z "$LINE" ] && LINE=$(echo "$LIST" | awk '/^-- /{ios=($2=="iOS"); taken=0; if(ios) sec=$0} ios && /iPhone/ && !/Duo/ && !taken {pick=sec " " $0; taken=1} END{print pick}')
UDID=$(echo "$LINE" | grep -oE '[0-9A-F]{8}-([0-9A-F]{4}-){3}[0-9A-F]{12}')
if [ -z "$UDID" ]; then
  echo "!! No iPhone simulator found. Install an iOS runtime in Xcode > Settings > Components."
  exit 1
fi
echo "   $LINE"
xcrun simctl boot "$UDID" 2>/dev/null || true
# Xcode 27 replaced Simulator.app with Device Hub.
open -b com.apple.dt.Devices 2>/dev/null || open -a Simulator 2>/dev/null || true
xcrun simctl list devices | grep "$UDID"

echo "== flutter pub get"
flutter pub get
echo "== flutter run on $UDID (r = hot reload, q = quit)"
script -q run_ios.log flutter run -d "$UDID"
