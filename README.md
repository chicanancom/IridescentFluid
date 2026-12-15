# Iridescent Fluid Simulator (macOS Wallpaper & Screen Saver)

Native macOS **Metal** live Desktop Wallpaper app, macOS Screen Saver (`.saver`), and interactive WebGL simulator.

## Contents

- `iridescent_fluid_simulator.html` — Interactive WebGL fluid shader simulator with palette & parameter controls.
- `IridescentFluidSaver/` — Native macOS Metal implementation:
  - `IridescentFluid.metal` — Metal Shading Language (MSL) port of the Simplex 3D Noise + Iridescent Silk wave + Film Grain shader.
  - `FluidMetalRenderer.swift` — Shared `MTKViewDelegate` renderer with smooth palette transitions and audio-reactive modulation.
  - `SystemAudioMonitor.swift` — CoreAudio Process Tap (`AudioHardwareCreateProcessTap`) for real-time bass/mid/beat-onset detection.
  - `IridescentFluidWallpaper.swift` — Desktop-level `NSWindow` live wallpaper app with Menu Bar controls (Pause/Resume, 60/30/15 FPS, Auto-pause on battery, Music Reactive toggle, 4 palettes).
  - `IridescentFluidSaverView.swift` — Native `ScreenSaverView` bundle (`IridescentFluid.saver`).
  - `build.sh` — Builds and installs `IridescentFluid.saver` into `~/Library/Screen Savers/` and builds `IridescentFluidWallpaper.app`.

## Build & Run (macOS 15+ / Apple Silicon)

```zsh
chmod +x IridescentFluidSaver/build.sh
./IridescentFluidSaver/build.sh
open IridescentFluidWallpaper.app
```
