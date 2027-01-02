#!/usr/bin/env python3
"""Generate an input-responsive DMG test cartridge and exercise static launchers."""
import os
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
BUILD = ROOT / "build"

def fixture(path):
    rom = bytearray(32768)
    rom[0x100:0x104] = bytes.fromhex("00 C3 50 01")
    rom[0x134:0x141] = b"MILO INPUT   "
    # Disable LCD, initialize tile 0/map, enable LCD, poll A via P1.
    # Released and pressed states map that tile's shade to distinct palettes.
    code = bytes.fromhex(
        "F3 31 FF DF 3E 00 E0 40 21 00 80 06 08 36 FF 23 36 00 23 05 20 F7 "
        "21 00 98 01 00 04 AF 22 0B 78 B1 20 F9 3E E4 E0 47 3E 91 E0 40 "
        "3E 10 E0 00 F0 00 F0 00 E6 01 28 06 3E E4 E0 47 18 F2 3E FC E0 47 18 EC"
    )
    rom[0x150:0x150 + len(code)] = code
    rom[0x14D] = (-sum(rom[0x134:0x14D]) - 25) & 255
    path.write_bytes(rom)

def run(*args, env=None):
    return subprocess.run([str(a) for a in args], check=True,
                          stdout=subprocess.DEVNULL, env=env)

def main():
    with tempfile.TemporaryDirectory(prefix="milogb-test-", dir=BUILD) as tmp:
        root = Path(tmp)
        rom = root / "input.gb"
        fixture(rom)
        released, pressed = root / "released.pgm", root / "pressed.pgm"
        run(BUILD / "milogb", "--frames", 5, "--keys", "FF", "--dump-fb", released, rom)
        run(BUILD / "milogb", "--frames", 5, "--keys", "FE", "--dump-fb", pressed, rom)
        assert released.read_bytes() != pressed.read_bytes(), "raw A input must affect rendered pixels"
        home = root / "home"
        home.mkdir()
        env = dict(os.environ, HOME=str(home))
        for scale in range(1, 5):
            ppm = root / f"player-{scale}.ppm"
            run(BUILD / "milogb", "--tty", "--no-audio", "--scale", scale,
                "--headless-frames", 3, "--dump-ui", ppm, rom, env=env)
            assert ppm.read_bytes().startswith(b"P6\n")
        data = home / ".local/share/HodgkinsStudios/MiloGB"
        assert {p.name for p in data.iterdir()} == {"SaveState", "Screenshots", "config"}
        help_image = root / "help.ppm"
        run(BUILD / "milogb", "--tty", "--no-audio", "--open-menu", 4,
            "--headless-frames", 1, "--dump-ui", help_image, rom, env=env)
        assert help_image.read_bytes().startswith(b"P6\n")
        entry_image = root / "path-entry.ppm"
        run(BUILD / "milogb", "--gui", "--tty", "--no-audio", "--path-entry",
            "--headless-frames", 1, "--dump-ui", entry_image, env=env)
        assert entry_image.read_bytes().startswith(b"P6\n")
        print("Player: active-low A, scales 1–4, Help menu, manual path field and clean data layout PASS")

if __name__ == "__main__":
    main()
