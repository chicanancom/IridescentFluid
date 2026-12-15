#!/bin/zsh
set -euo pipefail
cd "$(dirname "$0")"

./IridescentFluidSaver/build.sh
killall IridescentFluidWallpaper 2>/dev/null || true
sleep 0.4
open ./IridescentFluidWallpaper.app
