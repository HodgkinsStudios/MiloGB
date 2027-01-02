# Player guide

Run `./milogb-ui` in the binary distribution or `./build/milogb-ui` in a source build. Supply an uncompressed ROM path to start immediately, or a directory to use in the ROM browser. Both .gb and .gbc filenames are recognized, but only software that runs on a monochrome Game Boy is in scope. Scanning a .gbc file does not enable Color hardware.

## Controls

| Action | Default |
| --- | --- |
| Move | Arrow keys |
| A / B | Z / X |
| Start / Select | Enter / Backspace |
| Open browser / Reset / Pause | F1 / F3 / F5 |
| Save state / Load state | F6 / F8 |
| Screenshot / Menu | F9 / F10 |
| Toggle fullscreen / Mute / Quit | Escape / M / Q |

Escape also closes a modal. Under **Config → Input**, choose the keyboard or gamepad tab to change bindings. The X11 player reads standard Linux joystick nodes (/dev/input/js0 through js3); permissions and hardware availability depend on your host. Terminal input uses a separate backend and does not provide identical desktop key handling.

Use **Emulation** to select a state slot or a slower playback speed; **View** controls appearance and screenshots. The player places its data below `~/.local/share/HodgkinsStudios/MiloGB/`:

- `SaveState/`: five numbered slots shared across cartridges. Load with the same ROM and build; do not treat these files as a portable battery-save format.
- `Screenshots/`: PPM captures.
- `config/`: keyboard and gamepad bindings.

## Display and sound

Use `--x11` with a local X server, or `--tty` in a true-color terminal. The desktop options include `--scale 1` through `4`, `--palette 0` through `3` (DMG, Pocket, amber and grayscale), and `--theme 0` or `1` (dark/light). Live sound is optional and uses the OSS device `/dev/dsp`, not a native PipeWire or PulseAudio backend. Use `--no-audio` for silent operation. At normal speed, every guest frame is executed. Persistent audio-device backpressure pauses the player with a notice; resume when the device recovers, or mute to play silently. The on-screen FPS counter measures guest frames, not redraws. Fast-forward and slower playback remain explicit player controls.

## CLI

```sh
./milogb --info game.gb
./milogb --frames 120 --dump-fb frame.pgm --dump-wav audio.wav game.gb
```

`--keys` accepts an active-low hexadecimal joypad byte (FF = released). Bits 0–7 correspond to A, B, Select, Start, Right, Left, Up and Down (the raw core ABI). Use `--help` on either executable for its options.
