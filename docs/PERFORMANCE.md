# Performance and regression qualification

## 0.1.3: full-speed desktop optimization

The baseline for this pass was main revision `a1c3c3b73141fa55c6ee10a9ccbb27b102ac6ab4`, including the audio correction below. A seven-workload CPU profile and isolated alternating APU/PPU experiments informed the optimization. The experimental core changes were not promoted: although exact-state tests passed, they did not demonstrate reliable CPU-time gains. The final guest core is byte-for-byte unchanged.

The improved frontend preserves complete composition and actual frame boundaries. It expands common integer scales with direct pixel stores; retains stable opaque scene regions; repaints changed guest rows; suppresses transfers of identical composed chrome; carries the exact fractional DMG frame interval; and avoids unnecessary division for constant PCM interpolation endpoints.

### Measured frame-processing headroom

Three alternating pairs of 68 real composed frames were compared against the exact R3 frontend. Both versions ran the same generated guest input and synchronized test-only X11 event schedule (menu, pause/resume, resize, reset and expose). Every composed surface matched byte for byte; the protocol peer is not a physical monitor. The child process CPU measurements exclude the peer, and ratios are paired medians. Wire counts are actual X11 image request bytes.

| Workload | Baseline bytes | Optimized bytes | Reduced transfer | Paired CPU speed |
| --- | ---: | ---: | ---: | ---: |
| Authored input-responsive scene | 73,775,768 | 22,383,784 | 69.7% | 1.53× |
| Authored changing timeline scene | 73,775,768 | 63,042,808 | 14.5% | 1.82× |

Individual CPU samples remained noisy on the shared host. One static-scene pair was slower, and a separate 180-frame real-time timeline run over a test protocol peer produced variable measured wall cadence. Three final baseline/candidate paced pairs measured 49.20/48.59, 48.08/47.00 and 46.46/37.72 presentations/s on the competing cloud host, with the same exact guest pixels and converted PCM. These wall measurements do not demonstrate reliable physical full-speed pacing. The bounded deadlines and lower measured transfer and CPU work increase available headroom; a physical computer, speakers and monitor remain necessary for an end-to-end smoothness claim.

### Qualification

- All 2,678 12-frame raw guest diagnostic traces and all 142 indexed results exactly match R3, including clocks, state, framebuffer and source PCM.
- 4,096 exact assembly fractional deadline intervals at four speed settings. 68 exact complete composed X11-frame checks against forced full redraw, including event/resize/expose invalidation. Live 142-frame rewind/fast-forward controls retain exact viewport and 89,876 individually converted PCM words.
- The real PulseAudio pipe accepted 126,469 exact guest-derived PCM words with 23 independently matching one-second sink sequences; a separate actual null-sink loopback accepted 162,739 exact words, retaining the prior delayed-credit correction.
- Unchanged one-file executable, rewind and save state format, raw APU, and direct controller transport. No frame dropping, game-specific speed hacks, linked runtime dependencies or external audio helper.

## 0.1.3: audio delivery

The 0.1.2 player exported nonzero guest PCM but only attempted the legacy OSS device for live sound. Failure left the desktop silent. Version 0.1.3 delivers the same samples to a local PulseAudio-compatible server or directly to ALSA hardware before trying OSS.

| Check | Result |
| --- | --- |
| Real server and mixer | PulseAudio 17 accepted the interactive player's 48 kHz mono stream. All 127,850 submitted samples matched an independent conversion of the CLI’s original guest PCM. A private pipe-sink recording contained a continuous 48,000-sample sequence identical to that stream. The client requests total device latency, not just server-queue length, and defers a guest transition while transient device credits are unavailable. The preflight watchdog now resets on real output progress, so a backed-up desktop sink may continue draining without an erroneous pause. A separate real PulseAudio null-sink loopback reproduced the delayed startup and recovered with 161,802 transmitted samples identical to the reference conversion. The source was the authored integration cartridge. |
| Raw ALSA interface | A deterministic PCM device peer verified card/device search, rate fallback, stereo duplication, partial transfer, underrun recovery and discontinuity reset. |
| Guest regressions vs. 0.1.2 | All 2,678 short diagnostic traces matched, including guest state, framebuffer and original PCM. All 142 indexed records matched: 139 passes under the distributed runner and three outside the tested hardware profile. |
| Rewind | 610 forward transitions and 600 reverse transitions retained exact state and original PCM. |
| Packaging | One x86-64 ELF with no interpreter or dynamic library dependency. No change to the guest instruction or sound-generation paths. |

The local test supplied a private connected descriptor to the player because the test host cannot open a listening Unix socket. The server protocol, rate conversion and audio stream were real. A separate `make test-audio-server` exercises the **unmodified** executable and normal socket discovery on an ordinary Linux host. No physical ALSA device, speakers or PipeWire daemon were present for local qualification. A digital sink measurement is not a measurement at the loudspeaker or a new end-to-end frame-pacing benchmark.

## 0.1.2: desktop and transport

## Final single-file workflow qualification

The final prerelease has no built-in ROM library, directory scan, sorting, collection, recent-file index or ROM-directory persistence. A desktop Open ROM action uses the native chooser when available; otherwise a simple editable file path is shown. The old directory argument mode and browser symbols are removed entirely. Existing user folders are not modified.

The final source repeated the full 2,678-image, 142-indexed-record and eight paired cartridge gates with exact original outcomes. Actual X11 manual-path input accepted a mixed-case relative cartridge, continued the same exact guest sequence through invalid input and Cancel, then loaded an absolute Downloads path containing spaces and mixed-case extension as a fresh guest. The native process chooser protocol continued the matching exact guest timeline through cancellation and error and mounted a relative mixed-case file afterward. Actual ANSI terminal path entry and ordinary quicksave/transport routes also passed; a directory positional argument is rejected.

The final no-collection desktop repeated the 142-frame held reverse/fast-forward route, yielding 104,765 original guest samples and 89,876 independently matched converted sink samples. A separate 120-frame actual X11 comparison retained exact composed pixels and the same 157,352,640 → 119,214,568 wire-byte result. Shared-host stalls were handled without partial-request success reporting; physical screen/OSS hardware remains unverified.

## Baseline and unchanged guest model

The exact v0.1.1 reference was published main revision `9d74838539b4c2518167936e67acc7d2cef5bca7`, tree `e666e447064e7710e2361245ccb4529ddab4fbc7`. The core implementation is unchanged except its version string. The historical startup and diagnostic ledgers have not been reclassified.

| Gate | Verified result |
| --- | --- |
| Broad available diagnostic images | All 2,678 unique identities, 12 genuine frames each, exact state/clock/framebuffer/raw PCM records vs v0.1.1 |
| Indexed diagnostic records | All 142 identical: 139 under the distributed runner, three exclusions; historical stricter 128/11/3 retained |
| Representative core comparisons | Eight workloads, exact same-input state/clock/PCM, including authored MBC5 ROM and RAM bank exercise |
| Automated assembly history test | 610 forward transitions and 600 reverse transitions, exact state and reverse PCM |
| Extended history testing | Three fixtures, each 630 exact forward, 600 reverse, 50 different-input branched transitions; wrap, oldest, clear and shutdown pass |
| Five state slots | Original 81,920-byte format and exact state roundtrip, trailing-byte rejection before mutation |
| Actual native keyboard/controller | Four independently remapped actions persisted; held reverse/FF and save/load work through the desktop, legacy eight-key configuration retained |
| Actual native chooser protocol | Absolute mixed-case path, cancel, invalid path preserving the guest, relative mixed-case path; Downloads default; single manual path fallback |
| Viewport / renderer | 60 exact actual guest images per integer scale 1–4; compact 640×512, resize 960×720 and fullscreen 1280×900 with 5× centered guest pixels; all common guest pixels exact |

The broad archive test verifies bounded before/after equivalence, not a new universal diagnostic PASS count. The existing documented diagnostic workaround was not changed. The authorized commercial ROM files are not distributed.

## Live transport

The actual X11 desktop executed a frame-changing original DMG test cartridge. The held-control route restored 12 genuine historical states, executed 40 genuine fast-forward transitions, and compared every resulting viewport and every real submitted PCM sample to an independent core timeline/resampler. Normal and reverse use the nominal DMG rate; fast-forward presents one guest frame per iteration at a nominal 119.45 Hz. No guest frame is skipped. The speed converter intentionally follows the transport pitch and rate; it does not alter the guest APU.

The software audio ring was tested under forced nonblocking backpressure across five rates (32,000, 44,100, 44,151, 48,000 and 96,000 Hz) and all five active rates/directions. It produced 12,728,750 bytes exactly consumed by the independent sink with 514 bounded preflight stops, exact odd-byte wrap, discontinuity clearance and no silently lost sample bytes. An OSS driver delay query, when supported, estimates consumed bytes separately from submitted bytes. Neither this estimate nor a pipe read is physical speaker playback. The cloud environment has no physical OSS audio or gamepad device; the actual desktop protocol and joystick packet parser were exercised through inherited test-only endpoints. The production executable contains no test injection path.

## Larger desktop and optimization

The larger 640 × 512 canvas uses readable 7 × 10 glyphs and defaults to a 3× guest viewport when fitting the available display. The native X11 surface accepts actual window geometry and maximizes fitting integer fullscreen scale. A stable window can retain only proven-unchanged background areas: the complete guest viewport and live chrome are sent every presentation. Geometry, expose, modal, menu, theme or status layout changes force complete redraws.

A 120-frame actual X11 comparison against the same build forced to transmit full frames produced **120/120 exact complete composed images**. Wire bytes fell from 157,352,640 to 119,214,568 (24.2% fewer), player-process CPU time from 4.55 to 4.05 ms/frame (11.1% less). The uncapped peer received 102.15 and 113.42 complete images/s respectively on that paired observation. This is a measured desktop transport saving, not a claim that all workloads or hosts gain equally.

Measured live transport intervals were host-variable. One exact 142-transition held workflow had median normal 16.85 ms (p95 22.34, p99 128.06), reverse 16.33 ms (p95 18.47), and fast-forward 8.40 ms (p95 14.78, p99 17.76). Long shared-host stalls lowered the corresponding wall averages to about 50.0, 58.9 and 92.1 frames/s. The nominal deadlines are 16.74 ms at normal/reverse and 8.37 ms at fast-forward. The scheduler rebases after substantial stalls rather than dropping guest frames or forcing long bursts. A final independent source-build rerun produced 90 ordinary, 40 fast-forward and 12 reverse transitions; all 104,765 raw samples became 89,876 exact converted sink samples. Median intervals were 16.64/16.61/8.53 ms (normal/reverse/fast), with wall averages 56.66/59.25/100.62 frames/s. Physical locked refresh and speaker underruns remain unverified.

## Build reproduction

`make` produces the single standalone executable. `make test` builds the optional developer test library and an original test cartridge, verifies ELF independence, the core input ABI, four UI scales, data directories, and the exact bounded history regression. A separate clean source extraction rebuild is compared byte-for-byte to the packaged executable.

---

# Historical reference — 0.1.1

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
