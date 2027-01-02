.intel_syntax noprefix
.include "frontend/ui/ui_defs.inc"
# Local PulseAudio native protocol, also served by pipewire-pulse. The
# connection uses the local user's peer credentials. No mixer program,
# client library, shared memory, recording stream or network TCP is used.
# The wire format uses a 20-byte big-endian descriptor and tagged commands.
.macro be32 x
.byte ((\x)>>24)&255,((\x)>>16)&255,((\x)>>8)&255,(\x)&255
.endm
.macro u32 x
.byte 'L'
be32 \x
.endm
.section .rodata
pa_runtime_key: .asciz "XDG_RUNTIME_DIR="
pa_server_key: .asciz "PULSE_SERVER="
pa_suffix: .asciz "/pulse/native"
pa_timeout: .quad 0,250000          # bounded socket setup operations
pa_auth:
u32 8
u32 1
u32 13                               # protocol v13, in-band data only
.byte 'x'
be32 256
.zero 256                            # same-UID Unix peer authentication
pa_auth_end:
pa_name:
u32 9
u32 2
.byte 'P','t'
.asciz "application.name"
u32 7
.byte 'x'
be32 7
.asciz "MiloGB"
.byte 'N'
pa_name_end:
pa_create:
u32 3
u32 3
.byte 'a',3,1
be32 48000                           # S16_LE, mono
.byte 'm',1,0                        # mono channel map
u32 -1
.byte 'N'                            # default output selected by desktop
u32 32768
.byte '0'
u32 15360                            # 160ms total target including device
u32 3840                             # 40ms prebuffer before first output
u32 960
u32 0
.byte 'v',1
be32 65536                           # unity stream volume
.ascii "0000000"                     # no fixed device, format or channels
# Ask the server to include device latency in the target.
.byte '0','1','P','t'
.asciz "media.name"
u32 15
.byte 'x'
be32 15
.asciz "Game Boy audio"
.byte 'N'
pa_create_end:
.bss
.align 8
pa_addr: .space 110
pa_rx: .space 4116
pa_handshake: .space 4116
pa_frame: .space 8212
pa_have: .long 0
pa_credit: .long 0
pa_channel: .long 0
pa_pending: .long 0
pa_cursor: .long 0
.text
.global pulse_open,pulse_write,pulse_clean,pulse_poll_events
pulse_clean:
    xor eax,eax
    cmp dword ptr [rip+pa_pending],0
    sete al
    ret
pulse_poll_events:
    mov eax,1               # waiting for server request credits (POLLIN)
    cmp dword ptr [rip+pa_pending],0
    je 1f
    or eax,4                # partial packet also needs POLLOUT
1:  ret
# rdi=UI, return fd or -1. No side effects on user audio configuration.
pulse_open:
    push rbx
    push r12
    push r13
    mov r13,rdi
    mov word ptr [rip+pa_addr],1
    lea rsi,[rip+pa_server_key]
    call .env
    test rax,rax
    jz .use_runtime
    cmp dword ptr [rax],0x78696e75  # unix:
    jne 1f
    cmp byte ptr [rax+4],':'
    jne .pa_fail
    add rax,5
1:  cmp byte ptr [rax],'/'
    jne .pa_fail
    mov rsi,rax
    lea rdi,[rip+pa_addr+2]
    mov ecx,108
    call .copy
    jc .pa_fail
    jmp .connect
.use_runtime:
    lea rsi,[rip+pa_runtime_key]
    call .env
    test rax,rax
    jz .pa_fail
    cmp byte ptr [rax],'/'
    jne .pa_fail
    mov rsi,rax
    lea rdi,[rip+pa_addr+2]
    mov ecx,108
    call .copy
    jc .pa_fail
    lea rsi,[rip+pa_suffix]
    call .copy
    jc .pa_fail
.connect:
    lea rax,[rip+pa_addr]
    sub rdi,rax
    lea r12d,[rdi+1]
    mov eax,41
    mov edi,1
    mov esi,0x80001
    xor edx,edx
    syscall
    test rax,rax
    js .pa_fail
    mov ebx,eax
    mov edx,20                       # SO_RCVTIMEO
    call .settime
    test rax,rax
    js .close_fail
    mov edx,21                       # SO_SNDTIMEO
    call .settime
    test rax,rax
    js .close_fail
    mov eax,42
    mov edi,ebx
    lea rsi,[rip+pa_addr]
    mov edx,r12d
    syscall
    test rax,rax
    js .close_fail
    lea rsi,[rip+pa_auth]
    mov edx,pa_auth_end-pa_auth
    mov r12d,1
    call .command
    test eax,eax
    js .close_fail
    lea rsi,[rip+pa_name]
    mov edx,pa_name_end-pa_name
    inc r12d
    call .command
    test eax,eax
    js .close_fail
    lea rsi,[rip+pa_create]
    mov edx,pa_create_end-pa_create
    inc r12d
    call .command
    cmp eax,25
    jl .close_fail
    lea rsi,[rip+pa_handshake+20]
    cmp byte ptr [rsi+10],'L'
    jne .close_fail
    cmp byte ptr [rsi+20],'L'
    jne .close_fail
    mov eax,[rsi+11]
    mov [rip+pa_channel],eax         # wire-order stream channel
    mov eax,[rsi+21]
    bswap eax
    cmp eax,1048576
    ja .close_fail
    mov [rip+pa_credit],eax
    mov dword ptr [rip+pa_pending],0
    mov dword ptr [rip+pa_have],0
    mov edi,ebx
    mov eax,72
    mov esi,4
    mov edx,0x800
    syscall
    test rax,rax
    js .close_fail
    mov eax,ebx
    jmp .pa_ret
.close_fail:
    mov eax,3
    mov edi,ebx
    syscall
.pa_fail:
    mov eax,-1
.pa_ret:
    pop r13
    pop r12
    pop rbx
    ret
.settime:
    mov edi,ebx
    mov esi,1
    lea r10,[rip+pa_timeout]
    mov r8d,16
    mov eax,54
    syscall
    ret
.env:
    mov r8,[r13+UI_ENV_PTR]
    test r8,r8
    jz .noenv
1:  mov rax,[r8]
    test rax,rax
    jz .noenv
    xor edx,edx
2:  mov cl,[rsi+rdx]
    test cl,cl
    jz 3f
    cmp cl,[rax+rdx]
    jne 4f
    inc edx
    jmp 2b
3:  add rax,rdx
    ret
4:  add r8,8
    jmp 1b
.noenv:
    xor eax,eax
    ret
.copy:
    test ecx,ecx
    jz 2f
    lodsb
    mov [rdi],al
    test al,al
    jz 1f
    inc rdi
    dec ecx
    jmp .copy
1:  clc
    ret
2:  stc
    ret
# Bounded setup messages; send and parse a single tagged response.
.command:
    lea rdi,[rip+pa_handshake]
    mov eax,edx
    bswap eax
    mov [rdi],eax
    mov dword ptr [rdi+4],-1
    mov qword ptr [rdi+8],0
    mov dword ptr [rdi+16],0
    add rdi,20
    mov ecx,edx
    rep movsb
    lea rsi,[rip+pa_handshake]
    add edx,20
1:  call .send
    cmp rax,-4
    je 1b
    test rax,rax
    jle .bad
    add rsi,rax
    sub edx,eax
    jnz 1b
    lea rsi,[rip+pa_handshake]
    mov edx,20
    call .read_exact
    test eax,eax
    js .bad
    lea rsi,[rip+pa_handshake]
    cmp dword ptr [rsi+4],-1
    jne .bad
    cmp dword ptr [rsi+16],0
    jne .bad
    mov edx,[rsi]
    bswap edx
    cmp edx,4096
    ja .bad
    cmp edx,10
    jb .bad
    push rdx
    add rsi,20
    call .read_exact
    pop rdx
    test eax,eax
    js .bad
    lea rsi,[rip+pa_handshake+20]
    cmp byte ptr [rsi],'L'
    jne .bad
    cmp dword ptr [rsi+1],0x02000000
    jne .bad
    cmp byte ptr [rsi+5],'L'
    jne .bad
    mov eax,[rsi+6]
    bswap eax
    cmp eax,r12d
    jne .bad
    mov eax,edx
    ret
.read_exact:
    mov edi,ebx
    xor eax,eax
    syscall
    cmp rax,-4
    je .read_exact
    test rax,rax
    jle .bad
    sub edx,eax
    add rsi,rax
    test edx,edx
    jnz .read_exact
    xor eax,eax
    ret
.send:
    mov eax,44
    mov edi,ebx
    mov r10d,0x4000                  # MSG_NOSIGNAL, never alter process signals
    xor r8d,r8d
    xor r9d,r9d
    syscall
    ret
.bad:
    mov eax,-1
    ret
# edi=fd, rsi=PCM, edx=available bytes. Process explicit server credits,
# retain partial frames across writes, and never report unsent payload bytes.
pulse_write:
    push rbx
    push r12
    push r13
    mov ebx,edi
    mov r12,rsi
    mov r13d,edx
    mov edi,ebx
    call .requests
    test eax,eax
    js .pw_done
    cmp dword ptr [rip+pa_pending],0
    jne .pending
    mov ecx,r13d
    cmp ecx,[rip+pa_credit]
    cmova ecx,[rip+pa_credit]
    mov eax,8192
    cmp ecx,eax
    cmova ecx,eax
    and ecx,-2
    jz .later
    lea rdi,[rip+pa_frame]
    mov eax,ecx
    bswap eax
    stosd
    mov eax,[rip+pa_channel]
    stosd
    xor eax,eax
    stosd
    stosd
    stosd
    mov [rip+pa_pending],ecx
    sub [rip+pa_credit],ecx
    mov dword ptr [rip+pa_cursor],0
    mov rsi,r12
    rep movsb
.pending:
    mov eax,[rip+pa_cursor]
    lea rsi,[rip+pa_frame]
    add rsi,rax
    mov edx,[rip+pa_pending]
    add edx,20
    sub edx,eax
    call .send
    cmp rax,-4
    je .pending
    cmp rax,-11
    je .later
    test rax,rax
    jle .lost
    add [rip+pa_cursor],eax
    mov eax,[rip+pa_pending]
    lea edx,[rax+20]
    cmp [rip+pa_cursor],edx
    jb .pending
    mov dword ptr [rip+pa_pending],0
    jmp .pw_done
.later:
    mov eax,-11
    jmp .pw_done
.lost:
    mov eax,-32
.pw_done:
    cdqe
    pop r13
    pop r12
    pop rbx
    ret
# Incrementally assemble inbound server events, bounded at 4 KiB each.
# Read only a single message's remaining bytes so no later event is lost.
.requests:
    mov ecx,[rip+pa_have]
    mov edx,20
    lea rsi,[rip+pa_rx]
    cmp ecx,edx
    jb .more
    cmp dword ptr [rsi+4],-1
    jne .bad
    cmp dword ptr [rsi+16],0
    jne .bad
    mov edx,[rsi]
    bswap edx
    cmp edx,4096
    ja .bad
    cmp edx,10
    jb .bad
    add edx,20
    cmp ecx,edx
    jb .more
    mov dword ptr [rip+pa_have],0
    cmp byte ptr [rsi+20],'L'
    jne .bad
    mov eax,[rsi+21]
    bswap eax
    test eax,eax                     # PA_COMMAND_ERROR
    jz .bad
    cmp eax,64                       # PA_COMMAND_PLAYBACK_STREAM_KILLED
    je .bad
    cmp eax,61                       # PA_COMMAND_REQUEST
    jne .requests
    cmp ecx,40
    jne .bad
    mov eax,[rsi+31]
    cmp eax,[rip+pa_channel]
    jne .bad
    mov eax,[rsi+36]
    bswap eax
    add eax,[rip+pa_credit]
    jc .bad
    cmp eax,1048576
    ja .bad
    mov [rip+pa_credit],eax
    jmp .requests
.more:
    sub edx,ecx
    add rsi,rcx
    mov edi,ebx
    xor eax,eax
    syscall
    cmp rax,-4
    je .requests
    cmp rax,-11
    je .req_ok
    test rax,rax
    jle .bad
    add [rip+pa_have],eax
    jmp .requests
.req_ok:
    xor eax,eax
    ret
.section .note.GNU-stack,"",@progbits
