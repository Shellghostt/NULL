#!/usr/bin/env bash
# Hosted Ubuntu runners do not guarantee an Android SDK on PATH.
set -euo pipefail
sdk_root="${RUNNER_TEMP:?GitHub runner temp directory required}/null-android-sdk"
archive="${RUNNER_TEMP}/null-android-command-tools.zip"
curl --fail --location --retry 3 --output "$archive" \
  https://dl.google.com/android/repository/commandlinetools-linux-17093898_latest.zip
printf '%s  %s\n' \
  c71a5ad028f8cd0ed744b0876beb0007f93d082a7ba3e215685bb2b6420da9d3 \
  "$archive" | sha256sum --check
mkdir -p "$sdk_root/cmdline-tools"
unzip -q "$archive" -d "$sdk_root/cmdline-tools"
mv "$sdk_root/cmdline-tools/cmdline-tools" "$sdk_root/cmdline-tools/latest"
{
  echo "ANDROID_HOME=$sdk_root"
  echo "ANDROID_SDK_ROOT=$sdk_root"
  echo "ANDROID_USER_HOME=${RUNNER_TEMP}/null-android-user"
  echo "ANDROID_EMULATOR_HOME=${RUNNER_TEMP}/null-android-user"
  echo "ANDROID_AVD_HOME=${RUNNER_TEMP}/null-android-user/avd"
} >> "${GITHUB_ENV:?GitHub environment file required}"
{
  echo "$sdk_root/cmdline-tools/latest/bin"
  echo "$sdk_root/platform-tools"
  echo "$sdk_root/emulator"
} >> "${GITHUB_PATH:?GitHub path file required}"
