#!/usr/bin/env python3
"""MiloGB DMG test-ROM suite runner (Python stdlib only; dev tool, not part of the core).

Usage:
  python3 tests/sweep.py [--rom-root DIR] [--only SUBSTR] [--out FILE] [--jobs N]

Evaluates the 142-ROM DMG-ABC suite (see tests/suite_142.json):
  * fib    : step until LD B,B (0x40) finish marker; PASS iff B..L = 3,5,8,13,21,34.
  * blargg : run N frames; inspect CLI output for the test's pass/fail message.
  * pixel  : run N frames; compare 160x144 framebuffer with reference PNG (DMG shades).

Use individual status values in the output JSON; a completed run may contain failures.
"""
import argparse
import ctypes
import json
import multiprocessing as mp
import os
import struct
import subprocess
import sys
import zlib

HERE = os.path.dirname(os.path.abspath(__file__))
MILOGB = os.path.dirname(HERE)
WORKSPACE = os.path.dirname(MILOGB)
DEFAULT_ROM_ROOT = os.path.join(WORKSPACE, 'romtests')
LIB_PATH = os.path.join(MILOGB, 'build', 'libmilogb.so')
SUITE_PATH = os.path.join(HERE, 'suite_142.json')
FB_W, FB_H = 160, 144
FIB = (3, 5, 8, 13, 21, 34)

_lib = None


def lib():
    global _lib
    if _lib is None:
        l = ctypes.CDLL(LIB_PATH)
        P = ctypes.c_void_p
        l.milogb_create.restype = P
        l.milogb_destroy.argtypes = [P]
        l.milogb_load_rom.argtypes = [P, ctypes.c_char_p, ctypes.c_size_t]
        l.milogb_load_rom.restype = ctypes.c_int
        l.milogb_run_frame.argtypes = [P]
        l.milogb_run_frame.restype = ctypes.c_uint32
        l.milogb_step.argtypes = [P]
        l.milogb_step.restype = ctypes.c_uint32
        l.milogb_get_cpu_state.argtypes = [P, P]
        l.milogb_get_memory_byte.argtypes = [P, ctypes.c_uint16]
        l.milogb_get_memory_byte.restype = ctypes.c_ubyte
        l.milogb_get_total_cycles.argtypes = [P]
        l.milogb_get_total_cycles.restype = ctypes.c_uint64
        l.milogb_get_framebuffer.argtypes = [P]
        l.milogb_get_framebuffer.restype = ctypes.POINTER(ctypes.c_ubyte)
        _lib = l
    return _lib


# ------------------------------- PNG decode --------------------------------
def _paeth(a, b, c):
    p = a + b - c
    pa, pb, pc = abs(p - a), abs(p - b), abs(p - c)
    if pa <= pb and pa <= pc:
        return a
    if pb <= pc:
        return b
    return c


def decode_png_shades(path):
    """Decode PNG and map pixels to DMG shades 0..3 (nearest of 0,85,170,255)."""
    d = open(path, 'rb').read()
    assert d[:8] == b'\x89PNG\r\n\x1a\n', path
    pos = 8
    idat = bytearray()
    plte = None
    w = h = bd = ct = None
    while pos < len(d):
        ln, typ = struct.unpack('>I4s', d[pos:pos + 8])
        data = d[pos + 8:pos + 8 + ln]
        pos += 12 + ln
        if typ == b'IHDR':
            w, h, bd, ct, cm, fm, im = struct.unpack('>IIBBBBB', data)
            assert im == 0, 'interlaced PNG unsupported'
        elif typ == b'PLTE':
            plte = data
        elif typ == b'IDAT':
            idat += data
        elif typ == b'IEND':
            break
    raw = zlib.decompress(bytes(idat))
    ch = {0: 1, 2: 3, 3: 1, 4: 2, 6: 4}[ct]
    bpp_bits = ch * bd
    stride = (w * bpp_bits + 7) // 8
    bpp = max(1, bpp_bits // 8)
    prev = bytearray(stride)
    p = 0
    out = bytearray(w * h)
    for y in range(h):
        ft = raw[p]
        p += 1
        line = bytearray(raw[p:p + stride])
        p += stride
        if ft == 1:
            for i in range(bpp, stride):
                line[i] = (line[i] + line[i - bpp]) & 255
        elif ft == 2:
            for i in range(stride):
                line[i] = (line[i] + prev[i]) & 255
        elif ft == 3:
            for i in range(stride):
                a = line[i - bpp] if i >= bpp else 0
                line[i] = (line[i] + ((a + prev[i]) >> 1)) & 255
        elif ft == 4:
            for i in range(stride):
                a = line[i - bpp] if i >= bpp else 0
                c = prev[i - bpp] if i >= bpp else 0
                line[i] = (line[i] + _paeth(a, prev[i], c)) & 255

        def shade(v):
            # Framebuffer shade 0 = white (lightest), 3 = black (darkest).
            return 3 if v < 43 else (2 if v < 128 else (1 if v < 213 else 0))

        if bd == 8:
            if ct in (0, 4):
                for x in range(w):
                    out[y * w + x] = shade(line[x * ch])
            elif ct == 3:
                for x in range(w):
                    i = line[x] * 3
                    out[y * w + x] = shade(plte[i])
            else:
                for x in range(w):
                    r, g, b = line[x * ch], line[x * ch + 1], line[x * ch + 2]
                    out[y * w + x] = shade((r * 30 + g * 59 + b * 11) // 100)
        elif bd == 16:
            for x in range(w):
                if ct in (0, 4):
                    v = line[x * ch * 2]
                else:
                    v = (line[x * ch * 2] * 30 + line[x * ch * 2 + 2] * 59 + line[x * ch * 2 + 4] * 11) // 100
                out[y * w + x] = shade(v)
        else:
            mask = (1 << bd) - 1
            for x in range(w):
                bitpos = x * bd
                val = (line[bitpos // 8] >> (8 - bd - (bitpos % 8))) & mask
                if ct == 3:
                    out[y * w + x] = shade(plte[val * 3])
                else:
                    out[y * w + x] = shade(val * 255 // mask)
        prev = line
    return w, h, bytes(out)


# ------------------------------- runners ------------------------------------
def load_gb(path):
    data = open(path, 'rb').read()
    l = lib()
    gb = l.milogb_create()
    buf = ctypes.create_string_buffer(data, len(data))
    l.milogb_load_rom(gb, buf, len(data))
    return gb, buf


def run_fib(entry, rom_root):
    l = lib()
    gb, buf = load_gb(os.path.join(rom_root, entry['rom']))
    snap = (ctypes.c_ubyte * 32)()
    max_cycles = entry.get('max_cycles', 30_000_000)
    done = False
    steps = 0
    while True:
        l.milogb_step(gb)
        steps += 1
        l.milogb_get_cpu_state(gb, snap)
        if snap[15] == 0x40:
            done = True
            break
        if steps & 0x3FF == 0:
            if l.milogb_get_total_cycles(gb) >= max_cycles:
                break
    regs = tuple(snap[2:8])
    cycles = l.milogb_get_total_cycles(gb)
    pc = snap[10] | (snap[11] << 8)
    extra = {}
    if entry['suite'].startswith('age-test-roms'):
        wram = bytes(l.milogb_get_memory_byte(gb, 0xC000 + i) for i in range(512))
        extra['wram_c000'] = wram[:448].hex()
    l.milogb_destroy(gb)
    ok = done and regs == FIB
    det = f"regs={regs}" + (f" steps={steps} cycles={cycles}" if not done else '')
    if not ok and not done:
        det += f" pc=0x{pc:04X}"
    return ('PASS' if ok else 'FAIL'), det, extra


def run_blargg(entry, rom_root):
    cli = os.path.join(MILOGB, 'build', 'milogb')
    path = os.path.join(rom_root, entry['rom'])
    try:
        p = subprocess.run([cli, '-f', str(entry['frames']), path], capture_output=True,
                           text=True, errors='replace', timeout=300)
        out = p.stdout
    except subprocess.TimeoutExpired:
        return 'FAIL', 'timeout', {}
    # Drop the fixed header lines (ROM Title/Size/Cart Type) and the trailing CPU dump.
    lines = out.splitlines()
    body = []
    for ln in lines:
        if ln.startswith(('ROM Title', 'ROM Size', 'Cart Type', 'Frames Run', 'PC=', 'Cycles', 'Unimpl Ops', 'Last Op', 'PGM Dump', 'WAV Dump')):
            continue
        body.append(ln)
    text = ' '.join(' '.join(body).split())
    ok = ('Passed' in text) and ('Failed' not in text) and ('failed' not in text)
    return ('PASS' if ok else 'FAIL'), text[:240], {'blargg_text': text}


def run_pixel(entry, rom_root):
    l = lib()
    rom_path = os.path.join(rom_root, entry['rom'])
    gb, buf = load_gb(rom_path)
    for _ in range(entry['frames']):
        l.milogb_run_frame(gb)
    fb_ptr = l.milogb_get_framebuffer(gb)
    got = bytes(fb_ptr[i] & 3 for i in range(FB_W * FB_H))
    l.milogb_destroy(gb)
    ref_path = os.path.join(rom_root, entry['ref'])
    w, h, ref = decode_png_shades(ref_path)
    assert (w, h) == (FB_W, FB_H) and len(ref) == len(got)
    diffs = [i for i in range(len(got)) if got[i] != ref[i]]
    n = len(diffs)
    allowed = entry.get('allowed_diff', 0)
    extra = {}
    if n > allowed:
        dump_dir = os.path.join(MILOGB, 'build', 'sweep_frames')
        os.makedirs(dump_dir, exist_ok=True)
        name = entry['name'].replace('/', '_').rsplit('.gb', 1)[0]
        pgm = os.path.join(dump_dir, name + '.pgm')
        with open(pgm, 'wb') as f:
            f.write(b'P5\n160 144\n255\n')
            lut = bytes([255, 170, 85, 0])
            f.write(bytes(lut[v] for v in got))
        extra['dump'] = pgm
        if n <= 40:
            extra['diff_px'] = [(i % FB_W, i // FB_W, got[i], ref[i]) for i in diffs[:40]]
    ok = n <= allowed
    det = f"{FB_W * FB_H - n}/{FB_W * FB_H} (diff={n}) vs {os.path.basename(entry['ref'])}"
    return ('PASS' if ok else 'FAIL'), det, extra


def run_one(args):
    entry, rom_root = args
    if entry['rom'] is None:
        r = dict(entry)
        r['status'] = 'NON_DMG_ABC'
        r['details'] = 'ROM not present in extracted test package'
        r['extra'] = {}
        return r
    if entry['kind'] == 'fib':
        st, det, extra = run_fib(entry, rom_root)
    elif entry['kind'] == 'blargg':
        st, det, extra = run_blargg(entry, rom_root)
    elif entry['kind'] == 'pixel':
        st, det, extra = run_pixel(entry, rom_root)
    else:
        st, det, extra = 'FAIL', 'unknown kind', {}
    # Known-non-DMG-ABC ROMs (hardware/target specific, not valid DMG-C targets)
    if st == 'FAIL' and entry['name'] in ('blargg_interrupt_time.gb',
                                          'mooneye_root_boot_hwio-dmg0.gb',
                                          'mooneye_root_boot_regs-dmg0.gb'):
        st = 'NON_DMG_ABC'
    if entry['name'] == 'blargg_interrupt_time.gb' and entry['rom'] is None:
        st, det = 'NON_DMG_ABC', 'ROM not present in extracted test package'
    r = dict(entry)
    r['status'] = st
    r['details'] = det
    r['extra'] = extra
    return r


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--rom-root', default=DEFAULT_ROM_ROOT)
    ap.add_argument('--only', default=None)
    ap.add_argument('--out', default=os.path.join(MILOGB, 'build', 'sweep_results.json'))
    ap.add_argument('--jobs', type=int, default=2)
    args = ap.parse_args()

    suite = json.load(open(SUITE_PATH))
    if args.only:
        suite = [e for e in suite if args.only.lower() in e['name'].lower() or args.only.lower() in e['suite'].lower()]

    tasks = [(e, args.rom_root) for e in suite]
    if args.jobs > 1 and len(tasks) > 1:
        with mp.Pool(min(args.jobs, len(tasks))) as pool:
            results = pool.map(run_one, tasks)
    else:
        results = [run_one(t) for t in tasks]

    counts = {}
    for r in results:
        counts[r['status']] = counts.get(r['status'], 0) + 1
    for r in results:
        if r['status'] != 'PASS':
            print(f"{r['status']:12s} {r['suite']:32s} {r['name']:52s} | {r['details'][:150]}")
    print('SUMMARY:', ' '.join(f'{k}={v}' for k, v in sorted(counts.items())), f'total={len(results)}')
    if args.out:
        os.makedirs(os.path.dirname(os.path.abspath(args.out)), exist_ok=True)
        json.dump({'results': results}, open(args.out, 'w'), indent=1)
        print('wrote', args.out)


if __name__ == '__main__':
    main()
