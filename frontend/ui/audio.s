.intel_syntax noprefix
.include "core/defs.inc"
.include "frontend/ui/ui_defs.inc"

# OSS live playback. The core sample clock remains one sample per 95 T.
# A rational rate converter bridges that clock to the device's accepted rate;
# source PCM and offline export remain unchanged. A bounded byte queue handles
# short writes (including odd byte counts), EINTR and device backpressure.
.equ AUDIO_CAP, 65536
.equ AUDIO_RESERVE, 12288     # 2048 samples at up to 96 kHz plus rounding
.equ AUDIO_CLOCK, 4194304

.section .rodata
dev_dsp_path: .asciz "/dev/dsp"

.bss
.align 16
audio_buf:    .space (DMG_AUDIO_MAX_SAMPLES * 2)
audio_queue:  .space AUDIO_CAP
audio_param:  .long 0
audio_count:  .long 0
audio_phase:  .long 0
audio_step:   .long 0
audio_prev:   .long 0
audio_first:  .long 0
audio_fault:  .long 0
audio_poll:   .space 8

.text
.global ui_audio_init, ui_audio_prepare, ui_audio_push, ui_audio_close
.global ui_audio_flush, ui_audio_reset

# Explicit reset/mute/load boundary, not automatic loss on backpressure.
ui_audio_reset:
    mov dword ptr [rip + audio_count], 0
    mov dword ptr [rip + audio_phase], 0
    mov dword ptr [rip + audio_prev], 0
    mov dword ptr [rip + audio_first], 0
    ret

ui_audio_init:
    push rbx
    mov rbx, rdi
    call ui_audio_reset
    mov dword ptr [rip + audio_fault], 0
    mov dword ptr [rbx + UI_AUDIO_FD], -1
    cmp byte ptr [rbx + UI_NO_AUDIO], 0
    jne .off
    mov eax, SYS_OPEN
    lea rdi, [rip + dev_dsp_path]
    mov esi, (O_WRONLY | O_NONBLOCK)
    xor edx, edx
    syscall
    test rax, rax
    js .off
    mov dword ptr [rbx + UI_AUDIO_FD], eax
    mov dword ptr [rip + audio_param], AFMT_S16_LE
    mov esi, SNDCTL_DSP_SETFMT
    call .ioctl
    test eax, eax
    js .bad
    cmp dword ptr [rip + audio_param], AFMT_S16_LE
    jne .bad
    mov dword ptr [rip + audio_param], 1
    mov esi, SNDCTL_DSP_CHANNELS
    call .ioctl
    test eax, eax
    js .bad
    cmp dword ptr [rip + audio_param], 1
    jne .bad
    mov dword ptr [rip + audio_param], 44151
    mov esi, SNDCTL_DSP_SPEED
    call .ioctl
    test eax, eax
    js .bad
    mov eax, dword ptr [rip + audio_param]
    cmp eax, 32000
    jb .bad
    cmp eax, 96000
    ja .bad
    imul eax, DMG_SAMPLE_PERIOD
    mov dword ptr [rip + audio_step], eax
    xor eax, eax
    pop rbx
    ret
.ioctl:
    mov eax, SYS_IOCTL
    mov edi, dword ptr [rbx + UI_AUDIO_FD]
    lea rdx, [rip + audio_param]
    syscall
    ret
.bad:
    mov rdi, rbx
    call ui_audio_close
.off:
    mov eax, -1
    pop rbx
    ret

# Flush pending bytes. 0 means drained or temporarily blocked; negative means
# device fault. Keep queued samples intact on failure.
ui_audio_flush:
    push rbx
    mov rbx, rdi
    cmp dword ptr [rbx + UI_MUTED], 0
    jne .flush_ok
    cmp dword ptr [rbx + UI_AUDIO_FD], 0
    jl .flush_ok
    cmp dword ptr [rip + audio_fault], 0
    jne .flush_fail
.flush_loop:
    mov edx, dword ptr [rip + audio_count]
    test edx, edx
    jz .flush_ok
    mov eax, SYS_WRITE
    mov edi, dword ptr [rbx + UI_AUDIO_FD]
    lea rsi, [rip + audio_queue]
    syscall
    cmp rax, -4
    je .flush_loop
    cmp rax, -11
    je .flush_ok
    test rax, rax
    jle .flush_fault
    mov ecx, dword ptr [rip + audio_count]
    sub ecx, eax
    mov dword ptr [rip + audio_count], ecx
    lea rdi, [rip + audio_queue]
    lea rsi, [rdi + rax]
    rep movsb
    jmp .flush_loop
.flush_fault:
    mov dword ptr [rip + audio_fault], 1
.flush_fail:
    mov eax, -1
    pop rbx
    ret
.flush_ok:
    xor eax, eax
    pop rbx
    ret

# Reserve worst-case converted frame before advancing the guest.
ui_audio_prepare:
    push rbx
    mov rbx, rdi
    cmp dword ptr [rbx + UI_MUTED], 0
    jne .prep_ok
    cmp dword ptr [rbx + UI_AUDIO_FD], 0
    jl .prep_ok
    call ui_audio_flush
    test eax, eax
    js .prep_fail
    cmp dword ptr [rip + audio_count], (AUDIO_CAP - AUDIO_RESERVE)
    jbe .prep_ok
    mov eax, dword ptr [rbx + UI_AUDIO_FD]
    mov dword ptr [rip + audio_poll], eax
    mov dword ptr [rip + audio_poll+4], 4
    mov eax, SYS_POLL
    lea rdi, [rip + audio_poll]
    mov esi, 1
    mov edx, 20
    syscall
    mov rdi, rbx
    call ui_audio_flush
    test eax, eax
    js .prep_fail
    cmp dword ptr [rip + audio_count], (AUDIO_CAP - AUDIO_RESERVE)
    ja .prep_fail
.prep_ok:
    xor eax, eax
    pop rbx
    ret
.prep_fail:
    mov eax, -1
    pop rbx
    ret

# Drain source PCM once per actual guest frame. The output phase is in units
# of destination_rate * 95 and wraps at the master clock, so device rate
# mismatch cannot accumulate a queue over hours of ordinary play.
ui_audio_push:
    push rbx
    push r12
    push r13
    mov rbx, rdi
    mov rdi, qword ptr [rbx + UI_GB]
    test rdi, rdi
    jz .push_ok
    lea rsi, [rip + audio_buf]
    mov edx, DMG_AUDIO_MAX_SAMPLES
    call milogb_get_audio_samples
    test eax, eax
    jz .push_ok
    cmp dword ptr [rbx + UI_MUTED], 0
    jne .push_ok
    cmp dword ptr [rbx + UI_AUDIO_FD], 0
    jl .push_ok
    lea r12, [rip + audio_buf]
    lea r13, [r12 + rax*2]
    lea rdi, [rip + audio_queue]
    mov eax, dword ptr [rip + audio_count]
    add rdi, rax
    mov r8d, dword ptr [rip + audio_phase]
    mov r9d, dword ptr [rip + audio_step]
    mov r10d, dword ptr [rip + audio_prev]
.input:
    movsx r11d, word ptr [r12]
    add r12, 2
    cmp dword ptr [rip + audio_first], 0
    jne .advance
    mov r10d, r11d
    mov dword ptr [rip + audio_first], 1
.advance:
    add r8d, r9d
.output:
    cmp r8d, AUDIO_CLOCK
    jb .next
    sub r8d, AUDIO_CLOCK
    # Linear interpolation between consecutive guest samples; no change to
    # their count, timing or values inside the emulated APU.
    mov eax, r11d
    sub eax, r10d
    cdqe
    mov ecx, r8d
    imul rax, rcx
    cqo
    mov ecx, r9d
    idiv rcx
    mov ecx, r11d
    sub ecx, eax
    mov word ptr [rdi], cx
    add rdi, 2
    jmp .output
.next:
    mov r10d, r11d
    cmp r12, r13
    jb .input
    mov dword ptr [rip + audio_prev], r10d
    mov dword ptr [rip + audio_phase], r8d
    lea rax, [rip + audio_queue]
    sub rdi, rax
    mov dword ptr [rip + audio_count], edi
    mov rdi, rbx
    call ui_audio_flush
    jmp .push_ret
.push_ok:
    xor eax, eax
.push_ret:
    pop r13
    pop r12
    pop rbx
    ret

ui_audio_close:
    push rdi
    call ui_audio_reset
    pop rdi
    mov eax, dword ptr [rdi + UI_AUDIO_FD]
    test eax, eax
    js 1f
    push rdi
    mov edi, eax
    mov eax, SYS_CLOSE
    syscall
    pop rdi
    mov dword ptr [rdi + UI_AUDIO_FD], -1
1:  ret
