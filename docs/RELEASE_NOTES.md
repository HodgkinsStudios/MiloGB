# MiloGB 0.1.2 prerelease

**Target:** Linux x86-64, original monochrome Game Boy (DMG).

## Changes

- Live rewind through a bounded 600-transition RAM timeline with exact restored guest state and actual reverse-order PCM; forward resumption branches from the restored point.
- Twice-speed fast-forward presents each guest frame and converts actual audio at the corresponding playback rate. The 50%/25% speed options remain.
- Independent remappable keyboard/gamepad transport bindings, backward-readable input configuration and atomic five-slot legacy save-state writes.
- A larger readable 640 × 512 desktop with centered, integer-scaled guest display and fullscreen fitting.
- Native Open ROM chooser integration when available, with a dependency-free single-path fallback and transactional cartridge replacement. No ROM collection, directory scanning or stored recent paths.
- One statically linked assembly executable contains both the desktop and command-line runner. The optional developer library is build-time only.
- Bounded PCM ring transport, explicit host-audio discontinuity handling and X11 viewport/chrome rectangle transmission. Every real guest frame is still presented.

## Verification

The guest CPU, MMU, PPU, APU, timers and joypad logic are unchanged from v0.1.1. See [Performance and regression qualification](PERFORMANCE.md) for the exact same-input comparisons, live transport, state, audio, and desktop results. The historic diagnostic and startup ledgers are retained. No ROMs, firmware, commercial audio or screenshots are distributed.

DMG remains the target; native CGB, Super Game Boy enhancements, camera capture and two-cartridge pass-through remain unsupported. Physical device playback and monitor refresh are not guaranteed by measured cloud timing.

No repository-wide license was supplied with the project.
