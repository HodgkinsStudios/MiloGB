.intel_syntax noprefix
.include "core/defs.inc"
.include "frontend/ui/ui_defs.inc"

# Host audio routing. The core sample clock remains one sample per 95 T.
# A rational rate converter bridges that clock to the device's accepted rate;
# source PCM and offline export remain unchanged. A bounded byte queue handles
# short writes (including odd byte counts), EINTR and device backpressure.
.equ AUDIO_CAP, 65536
.equ AUDIO_RESERVE, 12288     # normal worst-case converted frame
.equ AUDIO_CLOCK, 4194304

.section .rodata
dev_dsp_path: .asciz "/dev/dsp"

.bss
.align 16
audio_buf:    .space (DMG_AUDIO_MAX_SAMPLES * 2)
audio_queue:  .space AUDIO_CAP
audio_param:  .long 0
audio_count:  .long 0
audio_head:   .long 0
audio_base_step: .long 0
audio_threshold: .long 0
audio_reserve: .long 0
audio_mode:   .long 0
audio_epoch_submitted: .quad 0
audio_epoch_consumed: .quad 0
audio_submitted: .quad 0
audio_consumed_est: .quad 0
audio_discarded_sw: .quad 0
audio_discarded_device: .quad 0
audio_delay_valid: .long 0
audio_delay_ticks: .long 0
audio_phase:  .long 0
audio_step:   .long 0
audio_prev:   .long 0
audio_first:  .long 0
audio_backend: .long 0      # 1 Pulse native, 2 ALSA PCM, 3 OSS
audio_fault:  .long 0
audio_started: .long 0
audio_waits: .long 0
audio_poll:   .space 8

.text
.global ui_audio_init, ui_audio_prepare, ui_audio_push, ui_audio_close
.global ui_audio_flush, ui_audio_reset, ui_audio_submit, ui_audio_set_transport

# Timeline discontinuity: explicitly retire queued host audio, never
# interpolate across unrelated directions/loads. Kernel reset is needed as
# well as the software ring; unsupported drivers are closed/reopened.
ui_audio_reset:
    push rbx
    mov rbx,rdi
    push r12
    mov r12,[rip+audio_epoch_submitted]
    call audio_delay
    mov eax,dword ptr [rip+audio_count]
    add qword ptr [rip+audio_discarded_sw],rax
    cmp dword ptr [rip+audio_delay_valid],0
    je 1f
    mov rax,qword ptr [rip+audio_epoch_submitted]
    sub rax,qword ptr [rip+audio_epoch_consumed]
    add qword ptr [rip+audio_discarded_device],rax
1:  call audio_clear
    mov edi,dword ptr [rbx+UI_AUDIO_FD]
    test edi,edi
    js .reset_retry
    cmp dword ptr [rip+audio_backend],1
    jne 1f
    # Disconnecting a local stream atomically retires its server queue.
    # A fresh stream with no queued or staged packet is already at its start.
    or r12,r12
    jnz .reset_reopen
    cmp dword ptr [rip+audio_fault],0
    jne .reset_reopen
    call pulse_clean
    test eax,eax
    jnz .reset_done
    jmp .reset_reopen
1:  cmp dword ptr [rip+audio_backend],2
    jne 2f
    call pcm_reset
    jmp 3f
2:  mov eax,SYS_IOCTL
    mov esi,SNDCTL_DSP_RESET
    xor edx,edx
    syscall
3:  test eax,eax
    js .reset_reopen
    mov dword ptr [rip+audio_fault],0
    jmp .reset_done
.reset_reopen:
    # Cannot prove queued old audio was discarded on this descriptor. Close
    # it rather than continuing to feed a stale timeline; renegotiate the host output.
    mov edi,dword ptr [rbx+UI_AUDIO_FD]
    mov eax,SYS_CLOSE
    syscall
    mov dword ptr [rbx+UI_AUDIO_FD],-1
.reset_retry:
    cmp dword ptr [rip+audio_started],0
    je .reset_done
    cmp dword ptr [rbx+UI_MUTED],0
    jne .reset_done
    mov rdi,rbx
    call ui_audio_init
.reset_done:
    xor eax,eax
    pop r12
    pop rbx
    ret

audio_clear:
    mov dword ptr [rip+audio_waits],0
    mov dword ptr [rip+audio_count],0
    mov dword ptr [rip+audio_head],0
    mov dword ptr [rip+audio_phase],0
    mov dword ptr [rip+audio_prev],0
    mov dword ptr [rip+audio_first],0
    mov qword ptr [rip+audio_epoch_submitted],0
    mov qword ptr [rip+audio_epoch_consumed],0
    mov dword ptr [rip+audio_delay_valid],0
    mov dword ptr [rip+audio_delay_ticks],0
    ret

# Query driver queued bytes, not physical loudspeaker output. Monotone
# estimated consumed bytes are valid only when the device supports this.
audio_delay:
    cmp dword ptr [rip+audio_backend],3
    jne .delay_unknown
    mov edi,dword ptr [rbx+UI_AUDIO_FD]
    test edi,edi
    js .delay_unknown
    mov eax,SYS_IOCTL
    mov esi,SNDCTL_DSP_GETODELAY
    lea rdx,[rip+audio_param]
    syscall
    test eax,eax
    js .delay_unknown
    mov ecx,dword ptr [rip+audio_param]
    mov rax,qword ptr [rip+audio_epoch_submitted]
    cmp rax,rcx
    jb .delay_unknown
    sub rax,rcx
    mov rdx,qword ptr [rip+audio_epoch_consumed]
    cmp rax,rdx
    jb .delay_unknown
    mov qword ptr [rip+audio_epoch_consumed],rax
    sub rax,rdx
    add qword ptr [rip+audio_consumed_est],rax
    mov dword ptr [rip+audio_delay_valid],1
    ret
.delay_unknown:
    mov dword ptr [rip+audio_delay_valid],0
    ret

# Speed conversion follows the guest transport, including reverse sample
# ordering supplied by the timeline. Normal uses the original ratio.
ui_audio_set_transport:
    push rbx
    push r12
    mov rbx,rdi
    mov r12d,esi
    cmp dword ptr [rip+audio_mode],esi
    je .mode_done
    call ui_audio_reset
    mov dword ptr [rip+audio_mode],r12d
    mov eax,dword ptr [rip+audio_base_step]
    mov ecx,AUDIO_CLOCK
    mov edx,AUDIO_RESERVE
    cmp r12d,TRANS_FAST
    jne 1f
    shl ecx,1
    jmp .mode_set
1:  cmp r12d,TRANS_HALF
    jne 2f
    shl eax,1
    shl edx,1
    jmp .mode_set
2:  cmp r12d,TRANS_QUARTER
    jne .mode_set
    shl eax,2
    shl edx,2
.mode_set:
    mov dword ptr [rip+audio_step],eax
    mov dword ptr [rip+audio_threshold],ecx
    mov dword ptr [rip+audio_reserve],edx
.mode_done:
    pop r12
    pop rbx
    ret

ui_audio_init:
    mov dword ptr [rip+audio_started],1
    push rbx
    mov rbx, rdi
    call audio_clear
    mov dword ptr [rip + audio_fault], 0
    mov dword ptr [rbx + UI_AUDIO_FD], -1
    cmp byte ptr [rbx + UI_NO_AUDIO], 0
    jne .off
    mov rdi,rbx
    call pulse_open
    test eax,eax
    js 1f
    mov [rbx+UI_AUDIO_FD],eax
    mov dword ptr [rip+audio_backend],1
    mov eax,48000
    jmp .rate_ok
1:  call pcm_open
    test eax,eax
    js 2f
    mov [rbx+UI_AUDIO_FD],eax
    mov dword ptr [rip+audio_backend],2
    mov eax,edx
    jmp .rate_ok
2:  mov dword ptr [rip+audio_backend],3
    mov eax, SYS_OPEN
    lea rdi, [rip + dev_dsp_path]
    mov esi, (O_WRONLY | O_NONBLOCK)
    xor edx, edx
    syscall
    test rax, rax
    js .off
    mov dword ptr [rbx + UI_AUDIO_FD], eax
    # Request a modest fragment buffer; devices may choose their own size.
    mov dword ptr [rip + audio_param], 0x0006000A
    mov esi,SNDCTL_DSP_SETFRAGMENT
    call .ioctl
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
.rate_ok:
    imul eax, DMG_SAMPLE_PERIOD
    mov dword ptr [rip + audio_base_step], eax
    mov dword ptr [rip + audio_step], eax
    mov dword ptr [rip + audio_threshold], AUDIO_CLOCK
    mov dword ptr [rip + audio_reserve], AUDIO_RESERVE
    mov dword ptr [rip + audio_mode], TRANS_IDLE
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
    lea rsi,[rip+audio_queue]
    mov ecx,dword ptr [rip+audio_head]
    add rsi,rcx
    mov eax,AUDIO_CAP
    sub eax,ecx
    cmp edx,eax
    cmova edx,eax
    cmp dword ptr [rip+audio_backend],1
    jne 1f
    call pulse_write
    jmp 3f
1:  cmp dword ptr [rip+audio_backend],2
    jne 2f
    call pcm_write
    jmp 3f
2:  mov eax,SYS_WRITE
    syscall
3:  cmp rax, -4
    je .flush_loop
    cmp rax, -11
    je .flush_ok
    test rax, rax
    jle .flush_fault
    # Any accepted PCM indicates the server/device is making progress.
    mov dword ptr [rip+audio_waits],0
    sub dword ptr [rip+audio_count],eax
    add dword ptr [rip+audio_head],eax
    and dword ptr [rip+audio_head],AUDIO_CAP-1
    add qword ptr [rip+audio_submitted],rax
    add qword ptr [rip+audio_epoch_submitted],rax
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
    inc dword ptr [rip+audio_delay_ticks]
    test dword ptr [rip+audio_delay_ticks],7
    jnz 1f
    call audio_delay
1:
    call audio_preflight_limit
    cmp dword ptr [rip+audio_count],eax
    jbe .prep_ok
    mov eax, dword ptr [rbx + UI_AUDIO_FD]
    mov dword ptr [rip + audio_poll], eax
    mov ecx,4
    cmp dword ptr [rip+audio_backend],1
    jne 5f
    call pulse_poll_events
    mov ecx,eax
5:  mov dword ptr [rip + audio_poll+4],ecx
    mov eax, SYS_POLL
    lea rdi, [rip + audio_poll]
    mov esi, 1
    mov edx, 20
    syscall
    mov rdi, rbx
    call ui_audio_flush
    test eax, eax
    js .prep_fail
    call audio_preflight_limit
    cmp dword ptr [rip+audio_count],eax
    jbe .prep_ok
    # No transition is advanced during transient backpressure. Retry on
    # the next paced UI iteration; enter explicit pause only if prolonged.
    inc dword ptr [rip+audio_waits]
    cmp dword ptr [rip+audio_waits],180
    jae .prep_fail
    mov eax,-2
    pop rbx
    ret
.prep_ok:
    mov dword ptr [rip+audio_waits],0
    xor eax, eax
    pop rbx
    ret
.prep_fail:
    mov eax, -1
    pop rbx
    ret

# Cap unsent bytes independently of the worst-case frame reservation.
# This prevents a large software backlog at ordinary speed while preserving
# headroom for the largest deliberately slowed sample packet.
audio_preflight_limit:
    mov eax,AUDIO_CAP
    sub eax,dword ptr [rip+audio_reserve]
    mov ecx,8192
    cmp dword ptr [rip+audio_mode],TRANS_HALF
    jne 1f
    shl ecx,1
1:  cmp dword ptr [rip+audio_mode],TRANS_QUARTER
    jne 2f
    shl ecx,2
2:  cmp eax,ecx
    cmova eax,ecx
    ret

# Drain source PCM once per actual guest frame. The output phase is in units
# of destination_rate * 95 and wraps at the master clock, so device rate
# mismatch cannot accumulate a queue over hours of ordinary play.
ui_audio_push:
    push rbx
    mov rbx,rdi
    mov rdi,qword ptr [rbx+UI_GB]
    test rdi,rdi
    jz 1f
    lea rsi,[rip+audio_buf]
    mov edx,DMG_AUDIO_MAX_SAMPLES
    call milogb_get_audio_samples
    mov edx,eax
    lea rsi,[rip+audio_buf]
    mov rdi,rbx
    call ui_audio_submit
    pop rbx
    ret
1:  xor eax,eax
    pop rbx
    ret

# state, raw signed PCM pointer, sample count. Every input word is processed;
# speed changes affect device-rate conversion only. Ring tail wraps without
# moving the remaining bytes after partial device writes.
ui_audio_submit:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov rbx,rdi
    test edx,edx
    jz .push_ok
    cmp edx,DMG_AUDIO_MAX_SAMPLES
    ja .push_fail
    cmp dword ptr [rbx+UI_MUTED],0
    jne .push_ok
    cmp dword ptr [rbx+UI_AUDIO_FD],0
    jl .push_ok
    mov r12,rsi
    lea r13,[rsi+rdx*2]
    lea r14,[rip+audio_queue]
    mov r15d,dword ptr [rip+audio_count]
    mov edi,dword ptr [rip+audio_head]
    add edi,r15d
    and edi,AUDIO_CAP-1
    mov r8d,dword ptr [rip+audio_phase]
    mov r9d,dword ptr [rip+audio_step]
    mov r10d,dword ptr [rip+audio_prev]
    test r9d,r9d
    jz .push_fail
.input:
    movsx r11d,word ptr [r12]
    add r12,2
    cmp dword ptr [rip+audio_first],0
    jne .advance
    mov r10d,r11d
    mov dword ptr [rip+audio_first],1
.advance:
    add r8d,r9d
.output:
    cmp r8d,dword ptr [rip+audio_threshold]
    jb .next
    sub r8d,dword ptr [rip+audio_threshold]
    cmp r15d,AUDIO_CAP-2
    ja .push_fail               # defensive; prepare reserved the maximum
    mov eax,r11d
    sub eax,r10d
    # Constant adjacent samples (and exact phase-zero boundaries) need
    # no division; the existing integer interpolation result is identical.
    jz .sample_direct
    test r8d,r8d
    jz .sample_direct
    cdqe
    mov ecx,r8d
    imul rax,rcx
    cqo
    mov ecx,r9d
    idiv rcx
    mov ecx,r11d
    sub ecx,eax
    jmp .sample_store
.sample_direct:
    mov ecx,r11d
.sample_store:
    mov word ptr [r14+rdi],cx
    add edi,2
    and edi,AUDIO_CAP-1
    add r15d,2
    jmp .output
.next:
    mov r10d,r11d
    cmp r12,r13
    jb .input
    mov dword ptr [rip+audio_prev],r10d
    mov dword ptr [rip+audio_phase],r8d
    mov dword ptr [rip+audio_count],r15d
    mov rdi,rbx
    call ui_audio_flush
    jmp .push_ret
.push_fail:
    mov eax,-1
    jmp .push_ret
.push_ok:
    xor eax,eax
.push_ret:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

# A hard device error needs a fresh output when the user explicitly resumes.
# Ordinary backpressure keeps the queued timeline intact and retries in place.
.global ui_audio_retry
ui_audio_retry:
    cmp dword ptr [rip+audio_fault],0
    jne ui_audio_reset
    ret

ui_audio_close:
    push rdi
    call audio_clear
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
