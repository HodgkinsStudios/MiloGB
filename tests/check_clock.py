#!/usr/bin/env python3
"""Verify the real assembly fractional deadline carry for each transport rate."""
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]

def main():
    source=(ROOT/"frontend/ui/ui_main.s").read_text()
    carry=source[source.index("\nui_pace_fraction:"):]
    with tempfile.TemporaryDirectory() as tmp:
        d=Path(tmp)
        asm='.intel_syntax noprefix\n.include "frontend/ui/ui_defs.inc"\n.text\n.global _start\n_start:\nlea r12,[rip+ctx]\n'
        # 1024 frames exactly cross the binary fractional denominator.
        for period, expected in [(16742706,17144531250),(8371353,8572265625),
                                 (33485412,34289062500),(66970824,68578125000)]:
            asm+=f'''
mov qword ptr [r12+UI_FRAME_PERIOD],{period}
mov dword ptr [r12+UI_PERIOD_FRAC],0
xor eax,eax
mov ebx,1024
1: call ui_pace_fraction
add rax,qword ptr [r12+UI_FRAME_PERIOD]
dec ebx
jnz 1b
mov rdx,{expected}
cmp rax,rdx
jne fail
cmp dword ptr [r12+UI_PERIOD_FRAC],0
jne fail
'''
        asm+='xor edi,edi\njmp exit\nfail: mov edi,1\nexit: mov eax,60\nsyscall\n'+carry+'\n.bss\nctx: .space UI_STATE_SIZE\n'
        (d/"test.s").write_text(asm)
        subprocess.run(["as","--64","-o",d/"test.o",d/"test.s"],cwd=ROOT,check=True)
        subprocess.run(["ld","-z","noexecstack","-o",d/"test",d/"test.o"],check=True)
        subprocess.run([d/"test"],check=True)
        print("DMG deadlines: 4,096 exact fractional frame intervals")
if __name__=="__main__":
    main()
