#!/usr/bin/env bash
# Disposable CI emulator only. Never targets an owner's physical phone.
set -euo pipefail
test "${GITHUB_ACTIONS:-}" = true
test -f "$RUNNER_TEMP/null-native/foundation.apk"
nohup "$ANDROID_HOME/emulator/emulator" -avd null_ci -port 5554 -memory 2048 -cores 2 \
  -no-window -no-audio -no-snapshot -no-boot-anim -gpu software \
  > "$RUNNER_TEMP/emulator.log" 2>&1 &
emulator_pid=$!
trap 'kill "$emulator_pid" 2>/dev/null || true' EXIT
booted=false
for attempt in {1..120}; do
  if ! kill -0 "$emulator_pid" 2>/dev/null; then
    tail -n 80 "$RUNNER_TEMP/emulator.log"
    exit 1
  fi
  if [ "$(timeout 10 adb -s emulator-5554 shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = 1 ]; then
    booted=true
    break
  fi
  sleep 2
done
if [ "$booted" != true ]; then
  echo 'Android emulator did not boot' >&2
  exit 1
fi
test "$(adb -s emulator-5554 shell getprop ro.build.version.sdk | tr -d '\r')" = 29
adb -s emulator-5554 shell input keyevent 82
adb -s emulator-5554 shell settings put system screen_off_timeout 1800000
cd "$(dirname "$0")/../app"
for name in foundation crypto local-vault vault-ui data-tools; do
  target=${name//-/_}
  # Software rendering avoids host graphics instability; this is not a GPU benchmark.
  flutter --quiet drive --enable-software-rendering --no-enable-impeller --keep-app-running \
    --use-application-binary "$RUNNER_TEMP/null-native/$name.apk" \
    --driver="test_driver/${target}_driver.dart" \
    --target="integration_test/${target}_test.dart" -d emulator-5554 2>&1 |
    sed -E 's#(https?|wss?)://(127\.0\.0\.1|localhost|\[::1\])[^[:space:]]*#[local debug endpoint]#g'
done
