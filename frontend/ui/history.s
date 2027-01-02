.intel_syntax noprefix
.include "core/defs.inc"
.include "frontend/ui/ui_defs.inc"

# Bounded same-session reverse timeline. Each entry contains the exact state
# before a guest frame, followed by that frame's actual drained PCM. The ring
# is anonymous RAM, and only snapshots produced internally enter the loader.
.equ HISTORY_FRAMES, 600
.equ H_COUNT, GB_STATE_SIZE
.equ H_PCM, H_COUNT + 8
.equ H_STRIDE, H_PCM + DMG_AUDIO_MAX_SAMPLES*2
.equ H_BYTES, H_STRIDE*HISTORY_FRAMES

.bss
.align 8
history_ptr: .quad 0
history_next: .long 0
history_count: .long 0
history_pending: .quad 0
history_pcm: .space DMG_AUDIO_MAX_SAMPLES*2

.text
.global ui_history_clear, ui_history_close, ui_history_begin
.global ui_history_commit, ui_history_reverse, ui_history_count

ui_history_clear:
    mov dword ptr [rip+history_next], 0
    mov dword ptr [rip+history_count], 0
    mov qword ptr [rip+history_pending], 0
    ret

ui_history_close:
    call ui_history_clear
    mov rdi, qword ptr [rip+history_ptr]
    test rdi, rdi
    jz 1f
    mov eax, SYS_MUNMAP
    mov esi, H_BYTES
    syscall
    mov qword ptr [rip+history_ptr], 0
1:  ret

ui_history_count:
    mov eax, dword ptr [rip+history_count]
    ret

# Before applying new input or advancing a frame; failure disables only
# history for this frame (ordinary forward execution remains available).
ui_history_begin:
    push rbx
    mov rbx, rdi
    mov qword ptr [rip+history_pending], 0
    cmp qword ptr [rbx+UI_GB], 0
    je .begin_fail
    mov rax, qword ptr [rip+history_ptr]
    test rax, rax
    jnz .begin_slot
    mov eax, SYS_MMAP
    xor edi, edi
    mov esi, H_BYTES
    mov edx, PROT_READ | PROT_WRITE
    mov r10d, MAP_PRIVATE | MAP_ANONYMOUS
    mov r8, -1
    xor r9d, r9d
    syscall
    test rax, rax
    js .begin_fail
    mov qword ptr [rip+history_ptr], rax
.begin_slot:
    mov ecx, dword ptr [rip+history_next]
    imul rcx, H_STRIDE
    add rax, rcx
    mov qword ptr [rip+history_pending], rax
    mov rsi, rax
    mov rdi, qword ptr [rbx+UI_GB]
    mov edx, GB_STATE_SIZE
    call milogb_save_state
    test eax,eax
    jnz .begin_fail
    pop rbx
    ret
.begin_fail:
    # No stale transition may be traversed after a forward frame for which
    # the snapshot could not be captured.
    call ui_history_clear
    mov eax,-1
    pop rbx
    ret

# Called exactly once after run_frame. Drain real PCM even with sound muted;
# commit it alongside the pre-frame snapshot and pass the identical words
# to the host transport. The guest state has its ordinary drained audio count.
ui_history_commit:
    push rbx
    push r12
    mov rbx,rdi
    lea rsi,[rip+history_pcm]
    mov r12,qword ptr [rip+history_pending]
    test r12,r12
    jz 1f
    lea rsi,[r12+H_PCM]
1:  mov rdi,qword ptr [rbx+UI_GB]
    mov edx,DMG_AUDIO_MAX_SAMPLES
    call milogb_get_audio_samples
    mov edx,eax
    lea rsi,[rip+history_pcm]
    test r12,r12
    jz .commit_audio
    mov dword ptr [r12+H_COUNT],eax
    lea rsi,[r12+H_PCM]
    inc dword ptr [rip+history_next]
    cmp dword ptr [rip+history_next],HISTORY_FRAMES
    jb 2f
    mov dword ptr [rip+history_next],0
2:  cmp dword ptr [rip+history_count],HISTORY_FRAMES
    jae .commit_audio
    inc dword ptr [rip+history_count]
.commit_audio:
    mov qword ptr [rip+history_pending],0
    mov rdi,rbx
    call ui_audio_submit
    pop r12
    pop rbx
    ret

# Reverse one genuine transition. Restore S(n-1), then reverse P(n) exactly
# by int16 sample, not byte. Pop the entry before any future forward branch.
# Return 1 success, 0 oldest boundary, -1 audio failure after restore.
ui_history_reverse:
    push rbx
    push r12
    push r13
    mov rbx,rdi
    cmp dword ptr [rip+history_count],0
    je .reverse_empty
    mov eax,dword ptr [rip+history_next]
    test eax,eax
    jnz 1f
    mov eax,HISTORY_FRAMES
1:  dec eax
    mov r13d,eax
    imul rax,H_STRIDE
    add rax,qword ptr [rip+history_ptr]
    mov r12,rax
    mov rdi,qword ptr [rbx+UI_GB]
    mov rsi,r12
    mov edx,GB_STATE_SIZE
    call milogb_load_state
    test eax,eax
    jnz .reverse_fail
    mov dword ptr [rip+history_next],r13d
    dec dword ptr [rip+history_count]
    mov edx,dword ptr [r12+H_COUNT]
    cmp edx,DMG_AUDIO_MAX_SAMPLES
    ja .reverse_fail
    lea rsi,[rip+history_pcm]
    test edx,edx
    jz .reverse_submit
    lea r8,[r12+H_PCM+rdx*2-2]
    mov rdi,rsi
    mov ecx,edx
.reverse_copy:
    mov ax,word ptr [r8]
    mov word ptr [rdi],ax
    sub r8,2
    add rdi,2
    dec ecx
    jnz .reverse_copy
.reverse_submit:
    mov rdi,rbx
    call ui_audio_submit
    test eax,eax
    js .reverse_ret
    mov eax,1
    jmp .reverse_ret
.reverse_fail:
    call ui_history_clear
    mov eax,-1
    jmp .reverse_ret
.reverse_empty:
    xor eax,eax
.reverse_ret:
    pop r13
    pop r12
    pop rbx
    ret
