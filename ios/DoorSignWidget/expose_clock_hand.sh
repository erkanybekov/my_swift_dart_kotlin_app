#!/bin/sh
# Build phase of DoorSignWidgetExtension: lets the widget call WidgetKit's
# undocumented `_clockHandRotationEffect` (see ClockHandRotation.swiftinterface).
#
# Copies the SDK's WidgetKit interface into the build folder, appends the
# missing declarations, and the target finds that copy before the SDK's one
# (SWIFT_INCLUDE_PATHS in DoorSignWidget.xcconfig). The calls still link
# against the real WidgetKit. Nothing from the SDK is checked into the repo.
set -eu

src="$SDKROOT/System/Library/Frameworks/WidgetKit.framework/Modules/WidgetKit.swiftmodule"
out="$DERIVED_FILE_DIR/WidgetKitSPI/WidgetKit.swiftmodule"
extra="$SRCROOT/DoorSignWidget/ClockHandRotation.swiftinterface"
mkdir -p "$out"

for interface in "$src"/*.swiftinterface; do
  case "$interface" in
    *.private.swiftinterface | *.package.swiftinterface) continue ;;
  esac
  target="$out/$(basename "$interface")"
  cat "$interface" "$extra" > "$target.tmp"
  # Rewriting an unchanged file would rebuild the module on every build.
  if cmp -s "$target.tmp" "$target"; then
    rm "$target.tmp"
  else
    mv "$target.tmp" "$target"
  fi
done
