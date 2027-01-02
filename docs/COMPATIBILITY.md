# Cartridge startup compatibility

The recorded study examined 1,549 cartridge entries (1,534 distinct CRC32 values). The [per-image ledger](data/startup.csv) includes the ROM name, byte size, CRC32, SHA-1, cartridge header type, original observation and any later observation. Names refer to test inputs and are not download links.

The initial sweep recorded 1,058 title screens, 252 intros and 165 boot/legal screens. Fifty-nine images had a white screen, black screen or visible anomaly. A targeted follow-up recorded a positive startup result for 58 of those 59. Combined, that is **1,533 positive results / 1,534 unique images (99.93%)**. The follow-up did not replay the entire original set.

**Pro Action Replay (Europe)**, CRC32 `A2A6A863`, is the exception. It requires a second cartridge connected through its pass-through slot; the study did not exercise this configuration. This is an accessory limitation, not proof of a bad dump.

## How to interpret the ledger

- **TITLE SCREEN, INTRO, BOOT/LEGAL:** original startup observations. A legal screen is not a verified title screen.
- **WHITE SCREEN, BLACK SCREEN, GLITCH/ANOMALY:** initial observations. If a follow-up exists, use it for the latest recorded status.
- **PASS:** a positive follow-up startup observation; the recorded frame and note identify its evidence when available.
- **PASSTHROUGH_HW:** the cartridge cannot be judged in a standalone configuration.

The records cover the supplied set and observed intervals only. They do not establish complete playability, timing accuracy, peripheral fidelity or universal compatibility. Versions 0.1.1 and 0.1.2 used six representative cartridges for fixed-length performance and equivalence comparisons, not a new commercial compatibility sweep.

## Relevant hardware changes in the tested source

Interrupt dispatch clears a pending delayed EI; STAT writes implement a DMG interrupt edge. The cartridge bus includes a Wisdom Tree bank latch and a Sachen multicart detector. Pocket Camera software can read a stubbed register bank: a camera menu loading does not establish photo capture. These startup improvements are distinct from the diagnostic-specific workaround described in [Hardware tests](ACCURACY.md).
