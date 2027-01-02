#!/usr/bin/env python3
"""Exercise raw ALSA negotiation and frame accounting without a physical sound card."""
import pathlib
import subprocess
import tempfile

ROOT = pathlib.Path(__file__).resolve().parents[1]

def main():
    with tempfile.TemporaryDirectory() as tmp:
        d = pathlib.Path(tmp)
        # Replace just the syscall instructions of the ALSA module with an
        # ABI peer; all argument construction and transfer code is production.
        src = (ROOT/'frontend/ui/alsa.s').read_text().replace('    syscall','    call fake_kernel')
        src += r"""
.text
.global _start
_start:
   call pcm_open
   cmp eax,7
   jne fail
   cmp edx,44100
   jne fail
   cmp dword ptr [rip+rejects],2
   jne fail
   mov edi,7
   lea rsi,[rip+src]
   mov edx,8
   call pcm_write
   cmp eax,4
   jne fail
   mov edi,7
   lea rsi,[rip+src+4]
   mov edx,4
   call pcm_write
   cmp eax,-11
   jne fail
   mov edi,7
   lea rsi,[rip+src+4]
   mov edx,4
   call pcm_write
   cmp eax,4
   jne fail
   mov edi,7
   call pcm_reset
   test eax,eax
   jnz fail
   cmp dword ptr [rip+prepared],3
   jne fail
   cmp dword ptr [rip+dropped],1
   jne fail
   cmp dword ptr [rip+writes],3
   jne fail
   xor edi,edi
   jmp exit
fail: mov edi,1
exit: mov eax,60
   syscall
fake_kernel:
   cmp eax,2
   je opened
   cmp eax,3
   je okay
   cmp eax,16
   jne fail
   cmp edi,7
   jne fail
   cmp esi,0xc2604111
   je hw
   cmp esi,0xc0884113
   je sw
   cmp esi,0x4140
   je prep
   cmp esi,0x4143
   je drop
   cmp esi,0x40184150
   jne fail
   inc dword ptr [rip+writes]
   cmp dword ptr [rip+writes],2
   je underrun
   cmp dword ptr [rip+writes],1
   jne last
   cmp qword ptr [rdx+16],4
   jne fail
   mov rcx,[rdx+8]
   cmp dword ptr [rcx],0xfedcfedc
   jne fail
   cmp dword ptr [rcx+4],0x7fff7fff
   jne fail
accept:
   mov qword ptr [rdx],2
   jmp okay
last:
   cmp qword ptr [rdx+16],2
   jne fail
   mov rcx,[rdx+8]
   cmp dword ptr [rcx],0x80008000
   jne fail
   cmp dword ptr [rcx+4],0x12341234
   jne fail
   jmp accept
underrun:
   mov qword ptr [rdx],-32
   jmp okay
opened:
   cmp byte ptr [rdi+13],'1'
   jne missing
   cmp byte ptr [rdi+15],'2'
   jne missing
   mov eax,7
   ret
missing: mov rax,-2
   ret
hw:
   cmp dword ptr [rdx+4],8
   jne fail
   cmp dword ptr [rdx+36],4
   jne fail
   cmp dword ptr [rdx+68],1
   jne fail
   cmp dword ptr [rdx+320],512
   jne fail
   cmp dword ptr [rdx+368],4096
   jne fail
   cmp dword ptr [rdx+296],44100
   jne reject
   cmp dword ptr [rdx+284],2
   jne fail
   jmp okay
reject:
   inc dword ptr [rip+rejects]
   mov rax,-22
   ret
sw:
   cmp qword ptr [rdx+32],2048
   jne fail
   cmp qword ptr [rdx+40],4096
   jne fail
   jmp okay
prep: inc dword ptr [rip+prepared]
   jmp okay
drop: inc dword ptr [rip+dropped]
okay: xor eax,eax
   ret
.data
src: .short 0xfedc,0x7fff,0x8000,0x1234
.bss
rejects: .long 0
prepared: .long 0
dropped: .long 0
writes: .long 0
"""
        (d/'test.s').write_text(src)
        subprocess.run(['as','--64','-o',d/'test.o',d/'test.s'],check=True)
        subprocess.run(['ld','-z','noexecstack','-o',d/'test',d/'test.o'],check=True)
        subprocess.run([d/'test'],check=True)
        print("ALSA UAPI peer: multicard discovery, rate fallback, stereo, partial frames, underrun and reset PASS")

if __name__ == '__main__':
    main()
