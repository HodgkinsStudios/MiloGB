# Architecture

MiloGB consists of one assembly core and two assembly frontends linked into a single executable for the Linux x86-64 System V ABI. The [public header](../include/milogb.h) is provided for C and C++ consumers; the emulator itself does not require a C runtime. An optional shared developer library exposes the same core ABI; the production executable never loads it.

| Component | Responsibility |
| --- | --- |
| `core/core.s`, `core/defs.inc` | State allocation, post-boot reset, cartridge setup, exported API and state layout |
| `core/cpu.s` | CPU instruction execution, interrupts and HALT |
| `core/mmu.s` | Memory and cartridge mapping, I/O register access and DMA |
| `core/ppu.s`, `core/apu.s` | LCD rendering and sound generation |
| `core/timer.s`, `core/joypad.s` | Divider, timer and joypad input |
| `frontend/main.s` | Command-line execution, serial reports and frame/audio export |
| `frontend/ui/` | Native X11 protocol and terminal backends, software rasterizer, input, PulseAudio protocol, ALSA and OSS output, and session tools |

## Using the core

Create an emulator with `milogb_create`, then call `milogb_load_rom` with a caller-owned byte buffer. The core retains the address: keep those bytes alive and unchanged for the lifetime of the loaded cartridge. Check the return value. Advance execution with `milogb_step` or `milogb_run_frame`; retrieve pixels with `milogb_get_framebuffer` (160 × 144 one-byte shade indices, 0–3) and copy generated mono samples with `milogb_get_audio_samples`. The raw active-low input mask is A, B, Select, Start, Right, Left, Up, Down in bits 0–7 respectively. Release the instance with `milogb_destroy` before releasing the ROM buffer.

`milogb_get_cpu_state` copies the register/timing snapshot defined by the header. State serialization uses a raw, build-dependent buffer; obtain its required length with `milogb_get_state_size`. A restore retains the live cartridge mapping. Use states from the same build and cartridge; there is no stable cross-version state ABI.

## Clock and desktop transport

The CPU advances timer, PPU and APU on each master T-cycle in the original order. Specialized one-dot entry points eliminate generic loop setup without batching or skipping guest work. The rasterizer expands each 160-pixel line once and copies the vertical repetitions; X11 sends each existing image request using two scatter/gather vectors. At normal speed the desktop runs one guest frame per presentation against an absolute monotonic deadline. Fast-forward requests twice that cadence without skipping a guest frame or image; reverse consumes one recorded transition per normal-rate presentation. The FPS counter measures completed guest frames, not UI redraws.

The player first opens a local PulseAudio-compatible Unix socket and requests a 48 kHz mono stream on the default output. Device routing stays with the desktop. Without the service, it tries direct ALSA PCM devices (48 or 44.1 kHz, stereo or mono), then legacy OSS. The ALSA stereo path duplicates each mono sample into both channels. The production executable uses neither a helper process nor an audio client library.

Live audio converts the guest sample clock (4,194,304 / 95 Hz) to the rate actually accepted by the device. A bounded ring queue retries short writes; persistent backpressure pauses guest execution before the next frame rather than silently dropping audio. Live sound follows the chosen transport rate; backwards playback reverses the actual PCM words at each recorded transition. Explicit direction/speed/load/reset changes retire queued host audio, avoiding interpolation across discontinuities. The OSS driver delay estimate, where available, differs from physical speaker playback. The emulated APU and raw PCM export remain unchanged.

## Desktop pacing and presentation

The X11 display sends a complete surface after any resize, expose, menu/modal interruption, theme or viewport geometry change. Consecutive stable gameplay frames retain the opaque background and border. Raw guest rows are compared against the prior 160 × 144 source and palette, then expanded and transmitted only where pixels differ; the menu and status bars are compared using their exact rendered pixels. All guest frames execute and each presentation terminates with an ordered X11 request marker, including identical frames. This marker is not a physical refresh timestamp.

Host deadlines use the original 70,224-clock frame period at 4,194,304 Hz and carry its fractional nanosecond remainder across ordinary iterations at each transport rate. The guest APU/PPU/CPU clock model is unchanged. A host stall can defer an emulation transition rather than skip a frame or discard queued PCM.

## Transport and host state

The 600-entry anonymous RAM history stores each exact pre-frame core snapshot with the corresponding generated PCM. A reverse transition pops and restores that state, then reverses the PCM words; resuming forward branches from the restored state. The history is not written to disk. ROM mounting is transactional and only successful replacement, reset or load invalidates the timeline. Five legacy save slots retain the raw 81,920-byte format and use atomic writes. Raw legacy files still have no ROM hash; same-cartridge use is required.

The 104-byte MGBCFG2 input file adds transport bindings after the eight existing guest controls in each device map. The 72-byte MGBCFG1 format remains readable and migrates only on an explicit Save. The desktop uses native chooser processes when available and otherwise presents a single ephemeral manual file path field; no directory scanning, collection, index or recent-path persistence. Neither chooser is linked or required.
