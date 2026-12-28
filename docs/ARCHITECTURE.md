# Architecture

MiloGB consists of one shared library and two small assembly frontends for the Linux x86-64 System V ABI. The [public header](../include/milogb.h) is provided for C and C++ consumers; the emulator itself does not require a C runtime.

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

Create an emulator with `milogb_create`, then call `milogb_load_rom` with a caller-owned byte buffer. The core retains the address: keep those bytes alive and unchanged for the lifetime of the loaded cartridge. Check the return value. Advance execution with `milogb_step` or `milogb_run_frame`; retrieve pixels with `milogb_get_framebuffer` (160 × 144 one-byte shade indices, 0–3) and copy generated mono samples with `milogb_get_audio_samples`. Release the instance with `milogb_destroy` before releasing the ROM buffer.

`milogb_get_cpu_state` copies the register/timing snapshot defined by the header. State serialization uses a raw, build-dependent buffer; obtain its required length with `milogb_get_state_size`. A restore retains the live cartridge mapping. Use states from the same build and cartridge; there is no stable cross-version state ABI.
