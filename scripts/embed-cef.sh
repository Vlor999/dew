#!/bin/zsh
# Embeds CEF (as a versioned framework) and the helper apps into Dew.app, then re-signs ad hoc.
# Called from the "Dew Package" aggregate target (env from Xcode) or manually: embed-cef.sh <app> <products-dir>
set -euo pipefail
APP="${1:-$BUILT_PRODUCTS_DIR/Dew.app}"
PRODUCTS="${2:-$BUILT_PRODUCTS_DIR}"
ROOT="${0:A:h:h}"
CEF_SRC="$ROOT/ThirdParty/cef/current/Release/Chromium Embedded Framework.framework"
FW_DIR="$APP/Contents/Frameworks"
DEST="$FW_DIR/Chromium Embedded Framework.framework"
mkdir -p "$FW_DIR"

STAMP="$PRODUCTS/.cef-embedded-stamp"
SRC_ID="$(readlink "$ROOT/ThirdParty/cef/current")"
if [[ ! -d "$DEST" || ! -f "$STAMP" || "$(cat "$STAMP")" != "$SRC_ID" ]]; then
  rm -rf "$DEST"
  mkdir -p "$DEST/Versions/A"
  rsync -a "$CEF_SRC/" "$DEST/Versions/A/"
  ln -sfn A "$DEST/Versions/Current"
  ln -sfn "Versions/Current/Chromium Embedded Framework" "$DEST/Chromium Embedded Framework"
  ln -sfn Versions/Current/Resources "$DEST/Resources"
  ln -sfn Versions/Current/Libraries "$DEST/Libraries"
  echo "$SRC_ID" > "$STAMP"
  codesign --force --sign - --timestamp=none "$DEST/Versions/A/Libraries/"*.dylib >/dev/null
  codesign --force --sign - --timestamp=none "$DEST" >/dev/null
fi

for H in "Dew Helper" "Dew Helper (GPU)" "Dew Helper (Renderer)" "Dew Helper (Plugin)" "Dew Helper (Alerts)"; do
  rsync -a --delete "$PRODUCTS/$H.app" "$FW_DIR/"
  codesign --force --sign - --timestamp=none "$FW_DIR/$H.app" >/dev/null
done
codesign --force --sign - --timestamp=none --entitlements "$ROOT/Config/Dew.entitlements" "$APP" >/dev/null
