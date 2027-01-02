# Build and test

MiloGB targets Linux on x86-64. The single production executable is statically linked from assembly objects and has no ELF interpreter or shared-library requirements. GNU Make and GNU Binutils (assembler, linker and readelf) are sufficient to build; Python 3 is needed for the supplied test tools. No C compiler, libc development headers, SDL or X11 client libraries are required.

```sh
make -j4
./build/milogb --version
./build/milogb --help
make test
```

`make` produces the standalone `build/milogb`. `make core` optionally builds `libmilogb.so` for developers and diagnostic tools. `make test` also builds that test-only library; it is not required or distributed with the executable. `make clean` removes the build directory.

## Test without a commercial cartridge

`make test` generates a small original cartridge in `build/test_rom.gb`, runs it for five frames, prints its serial output and writes a 160 × 144 PGM and a 44.1 kHz mono WAV. It also verifies the static executable, authored input fixture and desktop data layout. To exercise the player rather than the CLI:

```sh
./build/milogb --tty --no-audio --headless-frames 3 --dump-ui build/player.ppm build/test_rom.gb
```

The player image is a P6 PPM of the composed interface, not a raw Game Boy frame. For other test cartridges and comparison images, see [the separate diagnostic runner](ACCURACY.md). ROMs and reference screenshots are not distributed. The optional GitHub Actions workflow builds and runs the generated smoke test; it has no release or publish step.
