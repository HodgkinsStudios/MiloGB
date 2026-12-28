# MiloGB 0.1.0 prerelease

**Target:** Linux x86-64. **Scope:** first public-facing distribution candidate. The version string now agrees across the CLI, core, About dialog and documentation. This packaging pass does not change emulated CPU, video or audio behavior.

## Packages

- **Source**: assembly sources and public C header, Makefile, test tools, data ledgers, mascot and documentation. The generated build directory and historical workstation materials are excluded.
- **Linux x86-64**: rebuilt desktop player, CLI and core library with a quick-start README, player guide, release notes and mascot. Keep the shared library beside both executables.

## Packaging verification

The source builds with GNU Make and Binutils. The generated 32 KiB test cartridge printed `OK`, produced a 160 × 144 framebuffer and emitted nonzero PCM over five frames. A short run through the terminal player produced a 640 × 480 composed screen. ELF dependency inspection found no NEEDED entry on the core; each frontend needs only `libmilogb.so`. This check used a generated test program, not a commercial game.

## Limits of this prerelease

- DMG is the target; CGB-native and Super Game Boy enhancements are not supported by this release.
- Known diagnostic failures include STAT/Mode 3 timing and OAM behavior. See [Hardware tests](ACCURACY.md) for the 11 named tests and three exclusions.
- Game Boy Camera capture and two-cartridge pass-through are not implemented. The compatibility study is a startup study, not a full playthrough.
- Real speakers, physical controllers, an interactive X11 desktop and full commercial gameplay were not tested for this packaging pass.
- No repository-wide distribution license was present in the supplied project.
