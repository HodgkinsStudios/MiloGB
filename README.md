<p align="center"><img src="assets/brand/milogb.png" width="180" alt="MiloGB mascot: a tabby cat holding a Game Boy-style handheld" /></p>
<h1 align="center">MiloGB</h1>
<p align="center"><strong>Original Game Boy emulation for Linux</strong><br />An x86-64 assembly core, desktop player and command-line runner.</p>
<p align="center">
  <img alt="Version 0.1.3 prerelease" src="https://img.shields.io/badge/version-0.1.3%20prerelease-a44715?style=flat-square" />
  <img alt="Linux x86-64" src="https://img.shields.io/badge/platform-Linux%20x86--64-475569?style=flat-square" />
  <img alt="GNU assembly" src="https://img.shields.io/badge/language-GNU%20assembly-526735?style=flat-square" />
</p>
<p align="center"><a href="docs/USER_GUIDE.md">Player guide</a> · <a href="docs/BUILDING.md">Build and test</a> · <a href="docs/COMPATIBILITY.md">Cartridge results</a> · <a href="docs/ACCURACY.md">Hardware tests</a> · <a href="docs/RELEASE_NOTES.md">Release notes</a> · <a href="docs/PERFORMANCE.md">Performance</a></p>

MiloGB is a HodgkinsStudios technical showcase for the monochrome Game Boy (DMG). The emulator core, player and command-line interface are written in GNU assembly. They use Linux system calls directly: the single executable contains the assembly core, desktop player and command-line runner, with no ELF interpreter or linked runtime libraries. The desktop player speaks the X11 protocol directly, uses exact changed-row updates to reduce screen transfer work, and also has an ANSI terminal mode.

For the separately maintained Game Boy and Game Boy Color emulator, see [CipherGB_GBC](https://github.com/HodgkinsStudios/CipherGB_GBC).

## Start playing

Extract the Linux x86-64 package, open a terminal in its directory, and run:

```sh
./milogb "/path/to/game.gb"
```

With no file argument the player starts with a welcome screen. Open ROM launches an available native desktop chooser starting in Downloads, with a simple editable path field as the dependency-free fallback. MiloGB opens one cartridge at a time; it does not scan, index, import or manage ROM directories. If your environment has no local X11 display, use `--tty`. Live audio uses the desktop’s default PulseAudio output (including PipeWire’s PulseAudio service), then tries ALSA hardware and legacy OSS. MiloGB does not link an audio library or launch a helper. No game, boot ROM or commercial asset is included.

Hold B to rewind through up to 600 recent guest frames; hold T for twice-speed playback. Save/load use F6/F8 by default. All four transport actions can be configured separately for keyboard and gamepad. The timeline is held only in RAM and is cleared on a successful new ROM load, reset or state load.

For the command-line runner, use `./milogb --cli --help`. Older unambiguous CLI flags remain supported. Use `--gui` to explicitly select desktop mode.

To build the source archive, run `make`, then `./build/milogb`. See [Build and test](docs/BUILDING.md) for requirements and a generated test cartridge.

## Features

| Emulation | Player and tools |
| --- | --- |
| DMG CPU, interrupts, timer, joypad and OAM DMA | Direct X11 and 24-bit ANSI terminal frontends |
| 160 × 144 display with background, window and sprites | Four display palettes; larger 640 × 512 desktop, integer scaling and aspect-correct fullscreen |
| Four sound channels; 44.1 kHz mono PCM output | Desktop audio, ALSA and OSS with live rewind and speed-aware playback; offline WAV export |
| Cartridge banking, including MBC1/MBC1M, MBC2 and MBC5 | Keyboard and Linux joystick configuration, five state slots, rewind/fast-forward, remappable transport controls and screenshots |
| C-compatible core API (optional developer library) | Headless execution, PGM framebuffer export, CPU and memory inspection |

## Compatibility and accuracy

| Recorded study | Result | What it measures |
| --- | ---: | --- |
| Cartridge startup | 1,533 / 1,534 unique images classified positive | Includes boot/legal screens and intros; the remaining image requires pass-through hardware. |
| DMG diagnostic suite | 128 pass, 11 fail, 3 excluded (142 listed) | Results on the tested revisions and recorded fixtures, not a percentage of total hardware accuracy. |

These are historical observations from the original studies. Version 0.1.3 preserves them and adds real desktop audio, fractional deadline and exact display-output tests alongside the diagnostic and transport regressions; see [Performance and regression qualification](docs/PERFORMANCE.md). A positive startup result does not establish title-screen input, completed gameplay, correct sound or persistent saves. Untested games and revisions may exist. Pocket Camera software can start, but camera capture is not emulated. A Game Boy Color-only cartridge is outside this emulator’s target.

- [Cartridge compatibility and individual results](docs/COMPATIBILITY.md)
- [Diagnostic results, exceptions and known limitations](docs/ACCURACY.md)
- [Architecture and core API](docs/ARCHITECTURE.md)

## Attribution and licensing

MiloGB and its mascot are a HodgkinsStudios project. Game Boy is a Nintendo trademark; this project is independent of Nintendo. Test suites and commercial titles named in the evidence tables belong to their respective authors and rights holders. No project-wide license was supplied with this version; do not assume an open-source license.
