# Player guide

Run `./milogb` in the binary distribution or `./build/milogb` in a source build. The single executable launches the desktop by default. Use `--gui` to force desktop mode or `--cli` to invoke the command-line runner. Supply an uncompressed ROM file path to start immediately. The player has no managed ROM collection, directory scanner or recent-file list. Both .gb and .gbc filenames (including mixed-case extensions) are recognized; only cartridges compatible with monochrome Game Boy hardware are in scope.

## Open a cartridge

Select **File → Open ROM**, press F1, or choose **Open ROM** on the welcome screen. If installed, the desktop uses the native `zenity` or `kdialog` chooser starting in Downloads, or HOME if Downloads is absent. Neither program is required. Without one, a simple manual path field opens instead, starting in Downloads if available. Type one absolute or relative file path, use Ctrl+A to clear and Backspace to edit, then Enter/Open; Escape/Cancel exits without changing the active cartridge. The raw X11 fallback accepts ordinary ASCII including mixed-case names and spaces; native chooser/direct command-line paths also handle other filesystem names. Canceling or selecting an invalid file leaves the current cartridge and rewind history intact.

## Default desktop controls

| Action | Key |
| --- | --- |
| Move | Arrow keys |
| A / B | Z / X |
| Start / Select | Enter / Backspace |
| Open ROM / Reset / Pause | F1 / F3 / F5 |
| Rewind (hold) / fast-forward (hold) | B / T |
| Save state / Load state | F6 / F8 |
| Screenshot / Menu | F9 / F10 |
| Fullscreen / Mute / Quit | Escape / M / Q |

Under **Config → Input**, select Keyboard or Gamepad. Select a row and press the new key/button, then Save. The four transport controls are separately configurable; the default gamepad transport buttons are unassigned. Escape exits the panel. The X11 player reads Linux joystick nodes (/dev/input/js0 through js3) and auto-selects the active input device on activity. Terminal mode cannot report key release; B/T toggle rewind/fast-forward, O opens the manual path field, and [ / ] save/load. The terminal uses fixed keyboard controls, while compatible joystick bindings remain available.

## Rewind, fast-forward and states

Hold rewind to move through up to 600 recent guest frames (approximately ten seconds at normal speed); the real generated sound is played in reverse sample order. It stops at the oldest available frame without replaying old sound. Release to resume from the restored point. Hold fast-forward for 2× speed, including faster sound; every guest frame is executed and presented. Rewind takes priority if both controls are held.

Use **Emulation** to select one of five save slots or 50%/25% playback speed. A new ROM, reset or successful save-state load clears the temporary rewind history. Failed loads do not erase it. The player stores only ordinary persistent data below `~/.local/share/HodgkinsStudios/MiloGB/`:

- `SaveState/`: five numbered raw 81,920-byte slots. Existing same-cartridge slots remain readable; these raw files contain no ROM identity and are not a portable battery-save format.
- `Screenshots/`: PPM captures.
- `config/`: keyboard/gamepad bindings, including transport controls. Existing configuration loads without conversion until Save is selected.

## Display and sound

The desktop has a larger 640 × 512 initial logical canvas and a default 3× viewport. It fits the window/monitor and preserves the 160 × 144 guest aspect ratio at an integer scale. Use `--scale 1` through `4`, or fullscreen for a fitting larger integer scale. The four palettes and light/dark themes remain available.

Use `--x11` with a local X server, or `--tty` for a true-color terminal. Live sound follows the transport rate. On a normal Linux desktop, MiloGB opens the default PulseAudio-compatible output, including PipeWire’s PulseAudio service. Without one it tries an available ALSA playback device, then legacy OSS. No audio helper is required. If you see “No audio output available,” check that Mute is off, a desktop output is selected and your user can access it. If using a custom Pulse socket, set `PULSE_SERVER=unix:/absolute/path`. Remote/TCP servers are not supported. You can mute then unmute to retry after reconnecting a device. Transient device backpressure briefly defers the next guest transition; a sustained interval without any output progress pauses the player, preserving unsent audio; resume when the device recovers or mute for silent operation. Explicit transport changes discard stale queued audio. `--no-audio` disables the host device without changing the guest APU or rewind PCM.

## Command line

```sh
./milogb --cli --info game.gb
./milogb --cli --frames 120 --dump-fb frame.pgm --dump-wav audio.wav game.gb
```

`--keys` accepts a raw active-low hexadecimal joypad byte (FF = released). Bits 0–7 correspond to A, B, Select, Start, Right, Left, Up and Down. Existing unambiguous CLI flags select the CLI even without `--cli`; use `--gui --help` or `--cli --help` for the mode-specific options.
