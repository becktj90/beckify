#!/usr/bin/env bash
# Verify that a built Beckify app actually carries the CarPlay Driving Task
# entitlement, in BOTH places it has to survive signing:
#
#   1. the entitlements baked into the embedded provisioning profile
#      (embedded.mobileprovision), and
#   2. the entitlements signed into the app binary itself.
#
# Why this exists: the project signs with CODE_SIGN_STYLE = Automatic. If the
# App Store provisioning profile Xcode (or Xcode Cloud) regenerates for
# com.beckify.toolbox does not include the CarPlay Driving Task capability,
# the build still signs, uploads, and passes review — but the app silently
# never appears in CarPlay. The App ID having the capability enabled in the
# developer portal is NOT enough; the entitlement has to be present in the
# shipped binary and its profile. This script is the gate that proves it.
#
#   ios/scripts/verify_carplay_entitlement.sh <path>
#
# <path> may be a .app bundle, a .ipa file, or a .xcarchive. Exit status is 0
# only when com.apple.developer.carplay-driving-task is present with a Boolean
# true value in both the profile entitlements and the binary's signed
# entitlements; 1 when either is missing or false; 2 for usage or environment
# errors. Presence alone is not enough: Apple defines this entitlement as a
# Boolean, so a <false/> value must fail the gate.
#
# macOS only: it shells out to security(1), plutil(1), and codesign(1).
set -euo pipefail

ENTITLEMENT_KEY="com.apple.developer.carplay-driving-task"

usage() {
  sed -n '2,24p' "$0" | sed 's/^# \{0,1\}//'
}

fail_env() {
  echo "error: $1" >&2
  exit 2
}

# --- Environment guard -------------------------------------------------------

if [ "$(uname -s)" != "Darwin" ]; then
  fail_env "this check must run on macOS (it needs security, plutil, and codesign). Run it on the Mac that produced the archive."
fi
for tool in security plutil codesign unzip; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    fail_env "required tool '$tool' not found in PATH."
  fi
done

# --- Argument handling -------------------------------------------------------

if [ $# -ne 1 ]; then
  usage >&2
  exit 2
fi
case "$1" in
  -h | --help)
    usage
    exit 0
    ;;
esac

INPUT="$1"
if [ ! -e "$INPUT" ]; then
  fail_env "path does not exist: $INPUT"
fi

WORK_DIR="$(mktemp -d)"
trap 'rm -rf "$WORK_DIR"' EXIT

# --- Locate the .app bundle --------------------------------------------------

APP_PATH=""
case "$INPUT" in
  *.app)
    APP_PATH="$INPUT"
    ;;
  *.ipa)
    unzip -q "$INPUT" -d "$WORK_DIR/ipa"
    APP_PATH="$(find "$WORK_DIR/ipa/Payload" -maxdepth 1 -name '*.app' -type d | head -n 1)"
    ;;
  *.xcarchive)
    APP_PATH="$(find "$INPUT/Products/Applications" -maxdepth 1 -name '*.app' -type d | head -n 1)"
    ;;
  *)
    fail_env "unsupported input: $INPUT (expected a .app bundle, .ipa file, or .xcarchive)"
    ;;
esac
if [ -z "$APP_PATH" ] || [ ! -d "$APP_PATH" ]; then
  fail_env "could not locate a .app bundle inside: $INPUT"
fi
echo "App bundle: $APP_PATH"

# --- Check 1: embedded provisioning profile entitlements ---------------------

PROFILE="$APP_PATH/embedded.mobileprovision"
if [ ! -f "$PROFILE" ]; then
  fail_env "no embedded.mobileprovision in $APP_PATH (is this a signed build?)"
fi
if ! security cms -D -i "$PROFILE" >"$WORK_DIR/profile.plist"; then
  fail_env "could not decode $PROFILE with security cms -D."
fi
if ! plutil -extract Entitlements xml1 -o "$WORK_DIR/profile-entitlements.plist" "$WORK_DIR/profile.plist"; then
  fail_env "decoded provisioning profile has no Entitlements dictionary."
fi

# Parse the value for the exact key, not just its presence: in xml1 plist
# output the value element (<true/> or <false/>) immediately follows the
# <key> element, so require <true/> on the line after the key.
entitlement_is_true() {
  local plist_file="$1"
  [ -s "$plist_file" ] || return 1
  grep -A 1 -F "<key>${ENTITLEMENT_KEY}</key>" "$plist_file" | grep -q '<true/>'
}

PROFILE_OK=0
if entitlement_is_true "$WORK_DIR/profile-entitlements.plist"; then
  PROFILE_OK=1
fi

# --- Check 2: entitlements signed into the app binary ------------------------

# codesign defaults to a human-readable dictionary on newer macOS.
# Request XML explicitly and normalize compact, single-line output.
if ! codesign -d --entitlements - --xml "$APP_PATH" 2>/dev/null |
    plutil -convert xml1 -o "$WORK_DIR/binary-entitlements.plist" -; then
  fail_env "could not decode the signed app entitlements."
fi

BINARY_OK=0
if entitlement_is_true "$WORK_DIR/binary-entitlements.plist"; then
  BINARY_OK=1
fi

# --- Verdict -----------------------------------------------------------------

if [ "$PROFILE_OK" -eq 1 ]; then
  echo "PASS  provisioning profile entitlements include $ENTITLEMENT_KEY = true"
else
  echo "FAIL  provisioning profile entitlements do not include $ENTITLEMENT_KEY = true (missing or false)" >&2
  echo "      Regenerate the App Store provisioning profile for com.beckify.toolbox" >&2
  echo "      so it carries the CarPlay Driving Task capability, then re-archive." >&2
fi

if [ "$BINARY_OK" -eq 1 ]; then
  echo "PASS  app binary entitlements include $ENTITLEMENT_KEY = true"
else
  echo "FAIL  app binary entitlements do not include $ENTITLEMENT_KEY = true (missing or false)" >&2
  echo "      Check that the Beckify target signs with Beckify/Beckify.entitlements" >&2
  echo "      and that the profile used at archive time grants the entitlement." >&2
fi

if [ "$PROFILE_OK" -eq 1 ] && [ "$BINARY_OK" -eq 1 ]; then
  echo "OK: CarPlay Driving Task entitlement verified as Boolean true in profile and binary."
  exit 0
fi
exit 1
