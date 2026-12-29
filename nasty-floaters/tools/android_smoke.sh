#!/bin/bash
# Runs the real Android app on an emulated phone (used by the GitHub workflow, needs KVM):
#   1. taps from the title screen into a battle with bots
#   2. joins a battle hosted by the PC version on this machine, over the emulator's network
#   3. gets locked in the middle of that battle, and carries on with the same ship when it's unlocked
# Screenshots and logs go in build/smoke. Run from nasty-floaters/ with ../godot in place.
set -u
OUT=$PWD/build/smoke; mkdir -p "$OUT"
APP=com.threebl.nastyfloaters
ADB=$ANDROID_HOME/platform-tools/adb
fail() { echo "FAIL: $1"; $ADB logcat -d > "$OUT/logcat_fail.txt"; $ADB exec-out screencap -p > "$OUT/fail.png"; exit 1; }

build() {   # build NAME EXTRA_ARGS: an app for the emulator's Intel processor
  cp export_presets.cfg "$OUT/presets.bak"
  sed -i -e '/^\[preset.2.options\]/,$ s/^architectures\/x86_64=.*/architectures\/x86_64=true/' \
    -e 's/^architectures\/arm64-v8a=.*/architectures\/arm64-v8a=false/' -e 's/^architectures\/armeabi-v7a=.*/architectures\/armeabi-v7a=false/' \
    -e "s|^command_line/extra_args=.*|command_line/extra_args=\"$2\"|" export_presets.cfg
  ../godot --headless --path . --export-release Android "$OUT/$1.apk" > "$OUT/$1.export.log" 2>&1
  cp "$OUT/presets.bak" export_presets.cfg
  [ -f "$OUT/$1.apk" ] || { cat "$OUT/$1.export.log"; fail "export $1"; }
}
run() {     # install and start, with a clean log
  $ADB install -r "$OUT/$1.apk" || fail "install $1"
  $ADB logcat -c
  $ADB shell am start -n $APP/com.godot.game.GodotApp
}
shot() { $ADB exec-out screencap -p > "$OUT/$1.png"; }
check() {   # still running, and no script errors
  $ADB logcat -d > "$OUT/$1.log"
  $ADB shell pidof $APP > /dev/null || fail "$1: the app isn't running"
  grep -q "SCRIPT ERROR\|FATAL EXCEPTION" "$OUT/$1.log" && { grep -A3 "SCRIPT ERROR\|FATAL EXCEPTION" "$OUT/$1.log" | head -20; fail "$1: errors"; }
  echo "ok: $1"
}
tap() {     # tap X% Y% of the screen
  $ADB shell input tap $(($1 * W / 100)) $(($2 * H / 100)); sleep 2
}

build tap ""
build join "-- --join=10.0.2.2 --name=AndroidPhone --randominput --log"

$ADB wait-for-device
for i in $(seq 1 100); do [ "$($ADB shell getprop sys.boot_completed | tr -d '\r')" = 1 ] && break; sleep 3; done
$ADB shell settings put system accelerometer_rotation 0
$ADB shell settings put secure immersive_mode_confirmations confirmed
# A phone that has just been switched on for the first time restarts apps as it applies its theme.
sleep 60

run tap; sleep 20
read -r A B < <($ADB shell wm size | tail -1 | sed 's/.*: //; s/x/ /' | tr -d '\r')
W=$((A > B ? A : B)); H=$((A > B ? B : A)); echo "screen ${W}x${H}"
shot 1_menu; check menu
tap 66 66; shot 2_setup            # Battle the bots
tap 50 58; sleep 8; shot 3_battle  # START
$ADB shell input swipe $((W / 10)) $((H * 80 / 100)) $((W * 14 / 100)) $((H * 88 / 100)) 6000 &
sleep 4; shot 4_steering; wait $!
check battle
$ADB shell input keyevent KEYCODE_BACK; sleep 2; shot 5_paused; check paused
# Real phones switch to dark mode in the evening, and get put away and picked up again.
$ADB shell cmd uimode night yes; sleep 5; check dark_mode
$ADB shell input keyevent KEYCODE_HOME; sleep 4
$ADB shell am start -n $APP/com.godot.game.GodotApp; sleep 6; shot 5b_back_again; check back_again

../godot --headless --path . -- --host --spectate --bots=6 --weather=storm --autostart=30 --log --quit-after=240 > "$OUT/host.log" 2>&1 &
sleep 4
run join; sleep 60
shot 6_joined; check join
grep "CLIENT" "$OUT/join.log" | tail -2 | grep "has_data=true" || fail "never joined the PC's game"
grep -q "peers=1" "$OUT/host.log" || fail "the PC never saw the phone"
grep "peers=1" "$OUT/host.log" | tail -1

ship() { $ADB logcat -d | grep "CLIENT.*has_data=true" | tail -1 | grep -o " me=[0-9]*"; }
S1=$(ship)
$ADB shell input keyevent KEYCODE_SLEEP; sleep 30
tail -1 "$OUT/host.log"
tail -1 "$OUT/host.log" | grep -q "captains=0" || fail "nobody looked after the ship while the phone was locked"
$ADB logcat -c
$ADB shell input keyevent KEYCODE_WAKEUP; sleep 1; $ADB shell wm dismiss-keyguard; sleep 1
$ADB shell am start -n $APP/com.godot.game.GodotApp; sleep 15
shot 7_unlocked; check unlocked
tail -1 "$OUT/host.log"
tail -1 "$OUT/host.log" | grep -q "captains=1" || fail "the phone was unlocked, but never got its ship back"
S2=$(ship)
[ -n "$S1" ] && [ "$S1" = "$S2" ] || fail "the phone was sailing ship $S1, and then ship $S2"
echo "ok: locked for 30 seconds, and still ship$S2"
kill %% 2>/dev/null
echo PASS
