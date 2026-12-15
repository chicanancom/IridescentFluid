#!/bin/zsh
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT_DIR="$(dirname "$SCRIPT_DIR")"
BUILD_DIR="$SCRIPT_DIR/build"

# 1. Build IridescentFluid.saver (Metal)
BUNDLE_DIR="$BUILD_DIR/IridescentFluid.saver"
CONTENTS_DIR="$BUNDLE_DIR/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"
INSTALL_DIR="$HOME/Library/Screen Savers"

rm -rf "$BUNDLE_DIR"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"

cp "$SCRIPT_DIR/Info.plist" "$CONTENTS_DIR/Info.plist"
cp "$SCRIPT_DIR/IridescentFluid.metal" "$RESOURCES_DIR/IridescentFluid.metal"

swiftc -c \
  -target arm64-apple-macos15.0 \
  -parse-as-library \
  -module-name IridescentFluid \
  -O \
  "$SCRIPT_DIR/FluidMetalRenderer.swift" \
  "$SCRIPT_DIR/IridescentFluidSaverView.swift"

mv FluidMetalRenderer.o "$BUILD_DIR/FluidMetalRenderer.o"
mv IridescentFluidSaverView.o "$BUILD_DIR/IridescentFluidSaverView.o"

swiftc \
  -target arm64-apple-macos15.0 \
  -Xlinker -bundle \
  -framework Cocoa \
  -framework ScreenSaver \
  -framework Metal \
  -framework MetalKit \
  "$BUILD_DIR/FluidMetalRenderer.o" \
  "$BUILD_DIR/IridescentFluidSaverView.o" \
  -o "$MACOS_DIR/IridescentFluid"

codesign --force --deep --sign - "$BUNDLE_DIR"

mkdir -p "$INSTALL_DIR"
rm -rf "$INSTALL_DIR/IridescentFluid.saver"
cp -R "$BUNDLE_DIR" "$INSTALL_DIR/IridescentFluid.saver"

echo "Built and installed: $INSTALL_DIR/IridescentFluid.saver"

# 2. Build IridescentFluidWallpaper.app (Metal)
APP_DIR="$ROOT_DIR/IridescentFluidWallpaper.app"
rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"

cp "$SCRIPT_DIR/WallpaperInfo.plist" "$APP_DIR/Contents/Info.plist"
cp "$SCRIPT_DIR/IridescentFluid.metal" "$APP_DIR/Contents/Resources/IridescentFluid.metal"

swiftc -O \
  -target arm64-apple-macos15.0 \
  -framework Cocoa \
  -framework Metal \
  -framework MetalKit \
  -framework IOKit \
  -framework CoreAudio \
  -framework AudioToolbox \
  "$SCRIPT_DIR/FluidMetalRenderer.swift" \
  "$SCRIPT_DIR/SystemAudioMonitor.swift" \
  "$SCRIPT_DIR/IridescentFluidWallpaper.swift" \
  -o "$APP_DIR/Contents/MacOS/IridescentFluidWallpaper"

codesign --force --deep --sign - "$APP_DIR"
echo "Built: $APP_DIR"
