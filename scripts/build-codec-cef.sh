#!/bin/zsh
# Builds CEF 154.0.28 (branch 8037, commit 564dd6c) from source with proprietary codecs (H.264/AAC/HEVC)
# and packages it as ThirdParty/cef/<dist>_codecs (stock headers + wrapper, codec framework).
# Needs: ~100 GB disk, Xcode + Metal toolchain (`xcodebuild -downloadComponent MetalToolchain`), several hours.
# NOTE: the app must run Chromium with --disable-field-trial-config.
set -euo pipefail
ROOT="${0:A:h:h}"
WORK="${CEF_SOURCE_BUILD_DIR:-$HOME/Developer/cef-chromium-build}"
STOCK="$ROOT/ThirdParty/cef/cef_binary_154.0.28+g564dd6c+chromium-154.0.8037.58_macosarm64"
DEST="${STOCK}_codecs"
mkdir -p "$WORK"
[[ -f "$WORK/automate-git.py" ]] || curl -fsSL -o "$WORK/automate-git.py" https://raw.githubusercontent.com/chromiumembedded/cef/8037/tools/automate/automate-git.py
export GN_DEFINES="is_official_build=false is_debug=false proprietary_codecs=true ffmpeg_branding=Chrome symbol_level=0 blink_symbol_level=0 v8_symbol_level=0 treat_warnings_as_errors=false chrome_pgo_phase=0 dcheck_always_on=false"
if [[ ! -d "$WORK/src/chromium/src/out/Release_GN_arm64" ]]; then
  (cd "$WORK" && nice -n 15 python3 automate-git.py --download-dir="$WORK/src" --branch=8037 --arm64-build --no-debug-build \
     --build-target=cefsimple --no-chromium-history --no-distrib-docs --no-distrib-symbols --no-distrib-archive --build-log-file) || true
fi
export PATH="$WORK/src/depot_tools:$PATH"
(cd "$WORK/src/chromium/src" && nice -n 15 autoninja -C out/Release_GN_arm64 cefsimple)
[[ -d "$STOCK" ]] || "$ROOT/scripts/bootstrap-cef.sh" --dist "$STOCK"
rm -rf "$DEST"; mkdir -p "$DEST/Release/Chromium Embedded Framework.framework" "$DEST/build/libcef_dll_wrapper"
rsync -a --exclude build --exclude Release --exclude Debug --exclude tests/rpspike "$STOCK/" "$DEST/"
rsync -a "$WORK/src/chromium/src/out/Release_GN_arm64/Chromium Embedded Framework.framework/Versions/A/" "$DEST/Release/Chromium Embedded Framework.framework/"
strip -x "$DEST/Release/Chromium Embedded Framework.framework/Chromium Embedded Framework"
cp "$STOCK/build/libcef_dll_wrapper/libcef_dll_wrapper.a" "$DEST/build/libcef_dll_wrapper/"
ln -sfn "$DEST" "$ROOT/ThirdParty/cef/current"
echo "Codec CEF ready: $DEST"
