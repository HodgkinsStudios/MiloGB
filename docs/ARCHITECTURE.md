# Architecture

MiloGB consists of one assembly core linked into two assembly frontends for the Linux x86-64 System V ABI. The [public header](../include/milogb.h) is provided for C and C++ consumers; the emulator itself does not require a C runtime. An optional shared developer library exposes the same core ABI; neither production executable loads it.

| Component | Responsibility |
| --- | --- |
| `core/core.s`, `core/defs.inc` | State allocation, post-boot reset, cartridge setup, exported API and state layout |
| `core/cpu.s` | CPU instruction execution, interrupts and HALT |
| `core/mmu.s` | Memory and cartridge mapping, I/O register access and DMA |
| `core/ppu.s`, `core/apu.s` | LCD rendering and sound generation |
| `core/timer.s`, `core/joypad.s` | Divider, timer and joypad input |
| `frontend/main.s` | Command-line execution, serial reports and frame/audio export |
| `frontend/ui/` | Native X11 protocol and terminal backends, software rasterizer, input, OSS output and session tools |

## Using the core

Create an emulator with `milogb_create`, then call `milogb_load_rom` with a caller-owned byte buffer. The core retains the address: keep those bytes alive and unchanged for the lifetime of the loaded cartridge. Check the return value. Advance execution with `milogb_step` or `milogb_run_frame`; retrieve pixels with `milogb_get_framebuffer` (160 × 144 one-byte shade indices, 0–3) and copy generated mono samples with `milogb_get_audio_samples`. The raw active-low input mask is A, B, Select, Start, Right, Left, Up, Down in bits 0–7 respectively. Release the instance with `milogb_destroy` before releasing the ROM buffer.

`milogb_get_cpu_state` copies the register/timing snapshot defined by the header. State serialization uses a raw, build-dependent buffer; obtain its required length with `milogb_get_state_size`. A restore retains the live cartridge mapping. Use states from the same build and cartridge; there is no stable cross-version state ABI.

## Clock and desktop transport

The CPU advances timer, PPU and APU on each master T-cycle in the original order. Specialized one-dot entry points eliminate generic loop setup without batching or skipping guest work. The rasterizer expands each 160-pixel line once and copies the vertical repetitions; X11 sends each existing image request using two scatter/gather vectors. At normal speed the desktop runs one guest frame per presentation and paces against an absolute monotonic deadline. The FPS counter measures completed guest frames, not UI redraws.

Live OSS audio converts the guest sample clock (4,194,304 / 95 Hz) to the rate actually accepted by the device. A bounded queue retries short writes; persistent backpressure pauses guest execution before the next frame rather than silently dropping audio. The emulated APU and raw PCM export remain unchanged.
