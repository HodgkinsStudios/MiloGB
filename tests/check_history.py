#!/usr/bin/env python3
"""Bounded timeline regression; only assembly is linked into the test core."""
import ctypes as c
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
BUILD = ROOT / "build"
MOCK = """ .intel_syntax noprefix
.bss
.global observed_pcm, observed_count
observed_pcm: .space 4096
observed_count: .long 0
.text
.global ui_audio_submit
ui_audio_submit:
    mov dword ptr [rip+observed_count],edx
    lea rdi,[rip+observed_pcm]
    mov ecx,edx
    rep movsw
    xor eax,eax
    ret
"""
def main():
    stub = BUILD / "history_test_stub.s"
    stub.write_text(MOCK)
    obj = BUILD / "history_test_stub.o"
    subprocess.run(["as","--64","-o",str(obj),str(stub)],check=True)
    lib = BUILD / "history_test.so"
    subprocess.run(["ld","-shared","-Bsymbolic","-z","noexecstack","-o",str(lib),
                    str(obj),str(BUILD/"ui_history.o"),
                    *map(str,sorted(BUILD.glob("core_*.o")))],check=True)
    a = c.CDLL(str(lib))
    a.milogb_create.restype=c.c_void_p
    a.milogb_load_rom.argtypes=[c.c_void_p,c.c_void_p,c.c_size_t]
    for name in ("milogb_run_frame","milogb_destroy","ui_history_begin","ui_history_commit","ui_history_reverse"):
        getattr(a,name).argtypes=[c.c_void_p]
    a.milogb_save_state.argtypes=[c.c_void_p,c.c_void_p,c.c_uint32]
    a.milogb_get_audio_samples.argtypes=[c.c_void_p,c.c_void_p,c.c_uint32]
    a.milogb_set_joypad.argtypes=[c.c_void_p,c.c_uint8]
    data=(BUILD/"test_rom.gb").read_bytes();rom=c.create_string_buffer(data)
    guest=a.milogb_create();ref=a.milogb_create()
    assert not a.milogb_load_rom(guest,rom,len(data)) and not a.milogb_load_rom(ref,rom,len(data))
    ui=c.create_string_buffer(0x970);c.cast(ui,c.POINTER(c.c_void_p))[0]=guest
    pcm=(c.c_int16*2048)()
    observed=(c.c_int16*2048).in_dll(a,"observed_pcm");count=c.c_uint32.in_dll(a,"observed_count")
    snapshot=c.create_string_buffer(81920)
    def state(g):
        assert not a.milogb_save_state(g,snapshot,len(snapshot))
        b=bytearray(snapshot.raw);b[0x38:0x40]=bytes(8);return b
    history=[]
    for i in range(610):
        before=state(ref);assert state(guest)==before
        assert not a.ui_history_begin(ui)
        for g in (guest,ref):a.milogb_set_joypad(g,0xFE if i%3 else 0xFF)
        assert a.milogb_run_frame(guest)==a.milogb_run_frame(ref)
        n=a.milogb_get_audio_samples(ref,pcm,2048)
        assert not a.ui_history_commit(ui)
        assert count.value==n and list(observed[:n])==list(pcm[:n])
        history.append((before,list(pcm[:n])))
    assert a.ui_history_count()==600
    for before,p in reversed(history[-600:]):
        assert a.ui_history_reverse(ui)==1 and state(guest)==before
        assert count.value==len(p) and list(observed[:len(p)])==p[::-1]
    assert not a.ui_history_count() and not a.ui_history_reverse(ui)
    a.ui_history_clear();a.ui_history_close()
    a.milogb_destroy(guest);a.milogb_destroy(ref)
    print("History: 610 exact forwards, 600 exact reverse states/PCM, bounded oldest PASS")
if __name__=="__main__":main()
