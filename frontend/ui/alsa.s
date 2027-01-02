.intel_syntax noprefix
# Linux x86-64 PCM UAPI, direct interleaved S16_LE playback. No libasound.
.data
ac_path: .asciz "/dev/snd/pcmC0D0p"
.section .rodata
ac_rates: .long 48000,44100
.bss
.align 8
ac_hw: .space 608
ac_sw: .space 136
ac_xfer: .space 24
ac_stereo_buf: .space 16384
ac_ch: .long 0
.text
.global pcm_open,pcm_write,pcm_reset
# Return fd in eax, negotiated sample rate in edx. Try stereo first:
# many built-in codecs expose no native mono hardware format.
pcm_open:
    push rbx
    push r12
    push r13
    push r14
    push r15
    xor r12d,r12d
.card:
    xor r13d,r13d
.device:
    lea rdi,[rip+ac_path]
    lea eax,[r12+48]
    mov [rdi+13],al
    lea eax,[r13+48]
    mov [rdi+15],al
    xor r14d,r14d
.rate:
    mov r15d,2
.channels:
    mov eax,2
    lea rdi,[rip+ac_path]
    mov esi,0x80802
    xor edx,edx
    syscall
    test rax,rax
    js .nextdev
    mov ebx,eax
    lea rdi,[rip+ac_hw]
    xor eax,eax
    mov ecx,76
    rep stosq
    lea r8,[rip+ac_hw]
    mov dword ptr [r8+4],8           # RW_INTERLEAVED
    mov dword ptr [r8+36],4          # S16_LE
    mov dword ptr [r8+68],1          # STD subformat
    mov eax,260
1:  mov dword ptr [r8+rax+4],-1
    add eax,12
    cmp eax,404
    jb 1b
    mov dword ptr [r8+512],-1        # request all mask/interval selections
    mov ecx,284
    mov eax,r15d
    call .exact
    mov ecx,296
    lea rax,[rip+ac_rates]
    mov eax,[rax+r14*4]
    call .exact
    mov ecx,320
    mov eax,512
    call .exact
    mov ecx,368
    mov eax,4096
    call .exact
    mov edi,ebx
    mov esi,0xc2604111               # HW_PARAMS
    mov rdx,r8
    mov eax,16
    syscall
    test rax,rax
    js .close
    lea rdi,[rip+ac_sw]
    xor eax,eax
    mov ecx,17
    rep stosq
    lea rdx,[rip+ac_sw]
    mov dword ptr [rdx+4],1
    mov qword ptr [rdx+16],512
    mov qword ptr [rdx+24],1
    mov qword ptr [rdx+32],2048
    mov qword ptr [rdx+40],4096
    mov qword ptr [rdx+64],0x40000000
    mov edi,ebx
    mov esi,0xc0884113               # SW_PARAMS
    mov eax,16
    syscall
    test rax,rax
    js .close
    mov esi,0x4140                   # PREPARE
    call .io
    test rax,rax
    js .close
    mov [rip+ac_ch],r15d
    lea rdx,[rip+ac_rates]
    mov edx,[rdx+r14*4]
    mov eax,ebx
    jmp .ret
.close:
    mov edi,ebx
    mov eax,3
    syscall
    dec r15d
    jnz .channels
    inc r14d
    cmp r14d,2
    jb .rate
.nextdev:
    inc r13d
    cmp r13d,8
    jb .device
    inc r12d
    cmp r12d,8
    jb .card
    mov eax,-1
.ret:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
.exact:
    mov [r8+rcx],eax
    mov [r8+rcx+4],eax
    mov dword ptr [r8+rcx+8],4
    ret
.io:
    mov edi,ebx
    xor edx,edx
    mov eax,16
    syscall
    ret
pcm_reset:
    push rbx
    mov ebx,edi
    mov esi,0x4143                   # DROP before PREPARE
    call .io
    mov esi,0x4140
    call .io
    pop rbx
    ret
# Return signed consumed MONO BYTES, not expanded device bytes.
pcm_write:
    push rbx
    mov ebx,edi
    shr edx,1
    jz .again
    mov eax,4096
    cmp edx,eax
    cmova edx,eax
    mov [rip+ac_xfer+16],rdx
    cmp dword ptr [rip+ac_ch],2
    jne 2f
    mov ecx,edx
    lea rdi,[rip+ac_stereo_buf]
1:  movzx eax,word ptr [rsi]
    imul eax,65537
    stosd
    add rsi,2
    loop 1b
    lea rsi,[rip+ac_stereo_buf]
2:  mov [rip+ac_xfer+8],rsi
    mov qword ptr [rip+ac_xfer],0
    lea rdx,[rip+ac_xfer]
    mov edi,ebx
    mov esi,0x40184150               # WRITEI_FRAMES
    mov eax,16
    syscall
    test rax,rax
    js .result
    mov rax,[rip+ac_xfer]
.result:
    cmp rax,-32
    je .prepare
    cmp rax,-86
    je .prepare
    test rax,rax
    js .pwret
    jz .again
    cmp rax,[rip+ac_xfer+16]
    ja .fault
    add rax,rax
.pwret:
    pop rbx
    ret
.prepare:
    mov esi,0x4140
    call .io
    test rax,rax
    js .pwret
.again:
    mov rax,-11
    jmp .pwret
.fault:
    mov rax,-5
    jmp .pwret
.section .note.GNU-stack,"",@progbits
