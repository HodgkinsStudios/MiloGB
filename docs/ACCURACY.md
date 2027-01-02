# Hardware tests

The archived DMG diagnostic study lists **142 test images: 128 passed, 11 failed and 3 were excluded**. This is 128 / 139 (92.09%) among entries counted by the original study. The [complete ledger](data/diagnostics.csv) records each suite, test name, CRC32, SHA-256, verdict and diagnostic detail. These results predate v0.1.0. They remain the original ledger. The v0.1.1, v0.1.2 and v0.1.3 same-input regressions reran all available indexed fixtures and a separate broad diagnostic inventory; see [Performance and regression qualification](PERFORMANCE.md).

## What the result does and does not establish

The suite uses a mixture of completion-register checks, program-reported text, RAM comparisons and framebuffer comparisons. A pass means the recorded criterion was met for that fixture. It is not a claim of generally cycle-exact emulation.

One standalone Blargg OAM diagnostic is recognized by a code signature in the core, which wraps its output text pointer. Its recorded result must not be treated as independent proof of hardware behavior. No workaround was added or removed for this distribution.

## Outstanding diagnostics

| Suite | Test | Recorded observation |
| --- | --- | --- |
| mooneye/acceptance/ppu | `mooneye_ppu_intr_2_mode0_timing_sprites.gb` | regs=(66, 66, 66, 66, 66, 66) |
| mooneye/madness | `mooneye_madness_mgb_oam_dma_halt_sprites.gb` | 23022/23040 (diff=18) vs mooneye_madness_mgb_oam_dma_halt_sprites_expected.png |
| age-test-roms/halt | `age_halt_m0-interrupt-dmgC-cgbBCE.gb` | RAM diff 3/8 |
| age-test-roms/stat-interrupt | `age_stat-int-dmgC-cgbBCE.gb` | RAM diff 12/36 |
| age-test-roms/stat-mode | `age_stat-mode-dmgC-cgbBC.gb` | RAM diff 1/112 |
| age-test-roms/stat-mode-window | `age_stat-mode-window-dmgC.gb` | RAM diff 16/480 |
| age-test-roms/stat-mode-sprites | `age_stat-mode-sprites-dmgC-cgbBCE.gb` | RAM diff 85/256 |
| age-test-roms/oam | `age_oam-write-dmgC.gb` | RAM diff 3/48 |
| age-test-roms/oam | `age_oam-read-dmgC-cgbBC.gb` | regs=(0, 107, 20, 6, 152, 16) |
| age-test-roms/m3-bg | `age_m3-bg-bgp.gb` | 22228/23040 (diff=812) vs age_m3-bg-bgp-dmgC.png |
| age-test-roms/m3-bg | `age_m3-bg-scx.gb` | 22928/23040 (diff=112) vs age_m3-bg-scx-dmgC.png |

## Excluded entries

The historical classification was `NON_DMG_ABC`, not PASS. Two Mooneye boot tests target the DMG-0 revision. The Blargg interrupt-time entry has no ROM path in the distributed suite index: the exclusion and recorded failure are retained, but the index cannot reproduce this case as supplied. None of these exclusions demonstrates a bad ROM.

## Run a local subset

Build the project, supply your own test images and expected PNGs in the relative layout of [the suite index](../tests/suite_142.json), then run:

```sh
python3 tests/sweep.py --rom-root /path/to/fixtures --only cpu_instrs --jobs 1 --out build/cpu-results.json
```

Omit `--only` to run the indexed collection. The runner reports completion-register, text and pixel checks; it is not a reproduction of every historical RAM comparison. Inspect the JSON outcomes, not just the process exit code. Pixel checks use the reference image and any explicitly configured tolerance in the index. The fixtures themselves are not included.
