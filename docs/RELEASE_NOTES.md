# MiloGB 0.1.1 prerelease

**Target:** Linux x86-64, original monochrome Game Boy (DMG).

## Changes

- Optimized the CPU clock path, one-dot PPU/APU execution and PPU fetch/FIFO operations without altering guest timing.
- Expanded each display row only once per integer scale; X11 sends exact existing image requests directly from the framebuffer without an intermediate pixel copy.
- Absolute-deadline frame pacing and actual guest-frame FPS reporting. Corrected the desktop controller-mask translation; the raw core ABI remains unchanged.
- Live OSS sample-rate conversion, bounded queued output, explicit backpressure handling and validated device negotiation.
- Removed the obsolete Tools menu and its input-recording implementation. Existing personal data files are not changed.
- Both executables statically include the assembly core and require no linked runtime library or ELF interpreter. The optional developer library is available from source.

## Verification

The original and optimized cores were compared against the same authorized fixtures, with exact guest state, clock, pixel and raw PCM comparisons. See [Performance and regression qualification](PERFORMANCE.md) for the measured results, methodology and limitations. The historical diagnostic and startup ledgers remain intact. The source and Linux packages do not include cartridges, firmware or commercial assets.

## Scope

DMG remains the target. Native CGB, Super Game Boy enhancements, camera capture and two-cartridge pass-through remain outside the supported feature set. These are measured host results rather than a guarantee for every machine; physical audio and controller hardware were not available in the qualification environment.

No repository-wide license was supplied with the project.
