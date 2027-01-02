# MiloGB 0.1.3 prerelease

**Linux x86-64 · Original Game Boy (DMG)**

Fixed silent gameplay on systems that do not provide the legacy OSS sound device. The player now tries the desktop audio service first, then ALSA hardware and finally OSS. Opening a ROM at launch no longer opens the sound stream twice. If no output is available, MiloGB reports that on screen and on standard error.

The desktop now expands common integer scales with direct pixel stores and updates only changed guest rows and chrome on a stable X11 surface. Every emulated frame retains its presentation boundary. The scheduler carries the exact fractional DMG frame period at each transport speed, and constant PCM samples avoid unnecessary interpolation division.

The player and its audio backends are still one statically linked assembly executable. The emulated APU, raw audio export, save format, rewind history and transport controls are unchanged. See [Performance, audio and regression qualification](PERFORMANCE.md) for verified results and hardware-test limits.

## Previous release: 0.1.2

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
