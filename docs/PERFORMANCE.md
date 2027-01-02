# Performance and regression qualification — 0.1.1

## Baseline and scope

The reference was MiloGB 0.1.0, repository revision `dc06867fc61a93c44d5c72746ca617fee6b82955`. The supplied source archive and repository tree matched. The target remains the monochrome Game Boy (DMG); dual-mode cartridges are run in their DMG mode. No new CGB hardware support, game-specific shortcuts, frame skips, guest audio skips or diagnostic exceptions were introduced. A pre-existing diagnostic-output workaround is documented in [Hardware tests](ACCURACY.md) and was not changed.

### Core performance

The first measurements sampled the actual x86-64 core. The largest hot paths were per-T-cycle timer/PPU/APU stepping, PPU STAT evaluation and the Mode 3 FIFO. The promoted changes replace generic one-dot loop bookkeeping with specialized entry points, avoid recomputing an inactive STAT source, use exact FIFO bit shifts and SSE2 scratch-row operations, and retain the original CPU instruction and guest clock boundaries.

The paired timing harness used 40 alternating measured blocks of ten genuine guest frames per build following six warm-up blocks. It executed the same raw joypad sequence in both versions and used the thread CPU clock to reduce host scheduling noise. Each block verified complete emulated state (the process-specific live ROM address alone was normalized), clocks, framebuffer and raw PCM. Figures below are median paired baseline/candidate CPU-time ratios; 1.0 is unchanged.

| Workload | Speed ratio | Exact state, clocks, PCM |
| --- | ---: | --- |
| Authored original integration fixture | 1.390× | Yes |
| Representative DMG cartridge 1 | 1.148× | Yes |
| Representative DMG cartridge 2 | 1.240× | Yes |
| Representative DMG cartridge 3 | 1.209× | Yes |
| Representative DMG cartridge 4 | 1.300× | Yes |
| Representative DMG cartridge 5 | 1.036× | Yes |
| Representative DMG cartridge 6 | 1.232× | Yes |
| Authored dual-mode MBC5 ROM/RAM banking fixture | 1.296× | Yes |

The six private library cartridges cover ROM-only, MBC1, MBC1 with RAM/battery, and MBC2 with battery. The generated MBC5 fixture explicitly verified a ROM-bank-2 read and distinct RAM-bank-0/1 values on both builds. It is not a commercial GBC compatibility result. Measured workload gains are not universal; noisy CPU-time tails included individual regressions, and the small 1.036× paired ratio should not be read as a strong improvement by itself.

### Accuracy preservation

| Gate | Result |
| --- | --- |
| Available diagnostic archive | 2,724 image entries; 2,678 unique SHA-256 identities |
| Broad core observations | 2,678/2,678 completed 12 genuine guest frames in each build; exact records at frames 1, 2, 6 and 12, including state, framebuffer and cumulative raw PCM |
| Distributed indexed criteria | All 142 records exact before/after: 139 pass under the available runner, 3 excluded; the missing Blargg interrupt image was not invented |
| Randomized one-dot cross-check | 1,048,576 exact PPU/APU transitions and 1,024 complete state/PCM comparisons between specialized paths and generic implementations |
| Historical study | Original 128 pass, 11 fail, 3 excluded retained without reclassification |

The broad observations are a bounded execution/equivalence check, **not** 2,678 diagnostic verdicts. The currently distributed indexed runner does not reproduce every original stricter RAM/pixel criterion; the 139 pass result must not replace the historical 128/11/3 ledger. No claim is made of complete hardware accuracy, compatibility or CGB accuracy.

### Desktop and audio

The optimized rasterizer expands each source row once and copies identical vertical repetitions. Direct X11 scatter/gather transmission removes the intermediate image copy while preserving request order and all pixels. The 4 integer scales each produced 100/100 exact guest viewport images and identical wire byte counts in the before/after protocol comparison. There is no special frame-dropping path at normal speed.

The cloud backend was exercised through a test-only inherited local socket and protocol peer, which accepted real X11 requests and full images. No test endpoint is present in the production executable. The peer is not a physical monitor or compositor. On an ordinary scale-2 180-frame paced run, the original and optimized players presented 59.79 and 59.75 frames/s respectively; median interval 16.66 and 16.24 ms, p95 25.38 and 23.70 ms, p99 48.24 and 45.11 ms. The nominal DMG rate is 59.73 Hz. Host stalls and competing processes can still cause uneven wall-clock presentation.

Repeated scale-2 desktop tests also compared six private DMG cartridges and the authored banked MBC5 fixture. Three alternating 90-frame pairs per workload measured actual player-process CPU time (including presentation, excluding the peer). The paired median CPU-time speed ratios were 1.057×, 1.336×, 1.073×, 1.289×, 1.071×, 0.874× and 1.204× respectively. The initially slower sixth case was repeated for six longer 180-frame pairs: 5/6 wins and a 1.260× median ratio. Every common guest frame was identical, including the paced routes. One run could complete an extra presentation before processing the Quit event; comparisons used the equal first 100-frame prefix. The representative paced runs were more variable under shared-host load (candidate 49.18–64.04 frames/s over short intervals), so these measurements demonstrate additional CPU headroom, not locked physical refresh or audio performance on arbitrary hardware.

An authored input-sensitive cartridge exhibited both A press and release on the immediately following guest presentation, with measured injection-to-image delays of 10.84–17.95 ms. The test uncovered a pre-existing reversed nibble ordering at the desktop input/core boundary; this was corrected without changing the raw core or CLI input ABI. Actual F6/F8 and F9 routes retained normal save/load and screenshot functionality; the clean data layout contains only the ordinary state, screenshot and input configuration directories.

For live audio, the original APU sample clock is unchanged. A rational conversion handles the actual OSS rate without cumulative drift, and a bounded byte queue preserves partial-write ordering. Five device-rate cases (32–96 kHz) with nonblocking forced pipe backpressure produced 5,037,304 exact output bytes against an independent reference. Persistent backpressure stopped preflight before another guest frame; a device fault retained queued bytes. A separate real desktop run using an inherited 44.1 kHz test sink produced 132,855 converted samples from 133,008 actual APU samples, byte-for-byte equal to an independent conversion of the CLI's original PCM. No physical OSS device was available, so speaker continuity and actual hardware underrun counts are unverified. A physical computer/monitor and gamepad should still be tested.

### Reproduction

Run `make test` for the generated ROM, static ELF checks, raw A input, four viewport scales, the Help menu and empty-history data layout. `tests/sweep.py` supports separately obtained test images using the documented indexed layout. The release does not distribute third-party test images, commercial cartridges, private profiles, screenshots of commercial software or PCM from those cartridges.
