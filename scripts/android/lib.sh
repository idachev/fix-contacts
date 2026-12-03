# Shared helpers for the adb scripts. Source it; do not run it.

# adb is often installed with the Android SDK but not on PATH in non-interactive shells.
for dir in "${ANDROID_HOME:-}" "${ANDROID_SDK_ROOT:-}" "$HOME/Library/Android/sdk" "$HOME/Android/Sdk"; do
  [ -n "$dir" ] && [ -x "$dir/platform-tools/adb" ] && PATH="$PATH:$dir/platform-tools"
done
export PATH

# Stops the script unless exactly one device is connected and authorised.
require_device() {
  command -v adb >/dev/null || { echo "adb not found. Install Android platform-tools." >&2; exit 2; }
  [ "$(adb get-state 2>/dev/null)" = "device" ] || {
    echo "No device. Connect it over USB, unlock it, allow USB debugging." >&2
    exit 2
  }
}
