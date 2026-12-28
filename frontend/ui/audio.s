.intel_syntax noprefix
.include "core/defs.inc"
.include "frontend/ui/ui_defs.inc"

# ==============================================================================
# MiloGB UI — Direct OSS /dev/dsp Audio Output (Pure x86-64 GAS, Zero Deps)
# Pulls 16-bit signed mono 44.1 kHz samples via milogb_get_audio_samples().
# Includes optional 20 Hz RC AC-coupled high-pass filter (from MiloSMS).
# Falls back silently if /dev/dsp is unavailable or --no-audio is passed.
# ==============================================================================

.section .rodata
dev_dsp_path: .asciz "/dev/dsp"

.bss
.align 8
audio_buf:    .space (DMG_AUDIO_MAX_SAMPLES * 2)
audio_param:  .space 8
ac_prev_in:   .long 0
ac_prev_out:  .long 0

.text
.global ui_audio_init
.global ui_audio_push
.global ui_audio_close

# ------------------------------------------------------------------------------
# ui_audio_init(state [rdi]) -> eax (0=ok, -1=unavailable/disabled)
# ------------------------------------------------------------------------------
ui_audio_init:
    push    rbx
    mov     rbx, rdi
    mov     dword ptr [rbx + UI_AUDIO_FD], -1
    mov     dword ptr [rip + ac_prev_in], 0
    mov     dword ptr [rip + ac_prev_out], 0
    cmp     byte ptr [rbx + UI_NO_AUDIO], 0
    jne     .au_off

    mov     eax, SYS_OPEN
    lea     rdi, [rip + dev_dsp_path]
    mov     esi, (O_WRONLY | O_NONBLOCK)
    xor     edx, edx
    syscall
    test    rax, rax
    js      .au_off
    mov     dword ptr [rbx + UI_AUDIO_FD], eax

    mov     dword ptr [rip + audio_param], AFMT_S16_LE
    mov     eax, SYS_IOCTL
    mov     edi, dword ptr [rbx + UI_AUDIO_FD]
    mov     esi, SNDCTL_DSP_SETFMT
    lea     rdx, [rip + audio_param]
    syscall

    mov     dword ptr [rip + audio_param], 1
    mov     eax, SYS_IOCTL
    mov     edi, dword ptr [rbx + UI_AUDIO_FD]
    mov     esi, SNDCTL_DSP_CHANNELS
    lea     rdx, [rip + audio_param]
    syscall

    mov     dword ptr [rip + audio_param], DMG_SAMPLE_RATE
    mov     eax, SYS_IOCTL
    mov     edi, dword ptr [rbx + UI_AUDIO_FD]
    mov     esi, SNDCTL_DSP_SPEED
    lea     rdx, [rip + audio_param]
    syscall

    xor     eax, eax
    pop     rbx
    ret

.au_off:
    mov     eax, -1
    pop     rbx
    ret

# ------------------------------------------------------------------------------
# ui_audio_push(state [rdi]) — drains core APU buffer; optional AC high-pass
# ------------------------------------------------------------------------------
ui_audio_push:
    push    rbx
    push    r12
    mov     rbx, rdi
    mov     rdi, qword ptr [rbx + UI_GB]
    test    rdi, rdi
    jz      .ap_done
    lea     rsi, [rip + audio_buf]
    mov     edx, DMG_AUDIO_MAX_SAMPLES
    call    milogb_get_audio_samples
    test    eax, eax
    jz      .ap_done
    mov     r12d, eax               # sample count

    cmp     dword ptr [rbx + UI_MUTED], 0
    jne     .ap_done
    mov     edi, dword ptr [rbx + UI_AUDIO_FD]
    test    edi, edi
    js      .ap_done

    # Optional 20 Hz RC AC-coupled high-pass filter:
    # y[n] = x[n] - x[n-1] + (y[n-1] * 1021) >> 10
    jmp     .ap_write
    lea     rsi, [rip + audio_buf]
    mov     r8d, dword ptr [rip + ac_prev_in]
    mov     r9d, dword ptr [rip + ac_prev_out]
    xor     ecx, ecx
.ac_loop:
    cmp     ecx, r12d
    jge     .ac_save
    movsx   eax, word ptr [rsi + rcx*2]
    mov     edx, eax
    sub     eax, r8d                # x[n] - x[n-1]
    mov     r10d, r9d
    imul    r10d, 1021
    sar     r10d, 10
    add     eax, r10d               # y[n]
    mov     r8d, edx                # prev_in = x[n]
    mov     r9d, eax                # prev_out = y[n]
    # Clamp to int16 [-32768, 32767]
    cmp     eax, 32767
    jle     1f
    mov     eax, 32767
1:  cmp     eax, -32768
    jge     2f
    mov     eax, -32768
2:  mov     word ptr [rsi + rcx*2], ax
    inc     ecx
    jmp     .ac_loop
.ac_save:
    mov     dword ptr [rip + ac_prev_in], r8d
    mov     dword ptr [rip + ac_prev_out], r9d

.ap_write:
    mov     edi, dword ptr [rbx + UI_AUDIO_FD]
    mov     edx, r12d
    shl     edx, 1
    lea     rsi, [rip + audio_buf]
    mov     eax, SYS_WRITE
    syscall

.ap_done:
    pop     r12
    pop     rbx
    ret

# ------------------------------------------------------------------------------
# ui_audio_close(state [rdi])
# ------------------------------------------------------------------------------
ui_audio_close:
    mov     eax, dword ptr [rdi + UI_AUDIO_FD]
    test    eax, eax
    js      1f
    push    rdi
    mov     edi, eax
    mov     eax, SYS_CLOSE
    syscall
    pop     rdi
    mov     dword ptr [rdi + UI_AUDIO_FD], -1
1:  ret
