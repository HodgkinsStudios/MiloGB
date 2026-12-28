.intel_syntax noprefix
.include "core/defs.inc"
.include "frontend/ui/ui_defs.inc"

# ==============================================================================
# MiloGB UI — Extended Frontend Features (Pure x86-64 GAS, Zero Dependencies)
# All files saved inside $HOME/.local/share/HodgkinsStudios/MiloGB/:
#   - SaveState/milogb_slot<1..5>.sav
#   - Screenshots/shot_XXXX.ppm
#   - TAS/milogb_tas.bin
# ==============================================================================

.section .rodata
.global str_toast_rom_ok
.global str_toast_rom_fail
.global str_toast_ss_ok
.global str_toast_ss_fail
.global str_toast_ls_ok
.global str_toast_ls_fail
.global str_toast_shot_ok
.global str_toast_shot_fail
.global str_toast_theme_d
.global str_toast_theme_l
.global str_toast_spd100
.global str_toast_spd50
.global str_toast_spd25
.global str_toast_tas_rec
.global str_toast_tas_saved
.global str_toast_tas_play
.global str_toast_tas_done
.global str_toast_tas_none
.global str_toast_slot

str_toast_rom_ok:    .asciz "ROM loaded!"
str_toast_rom_fail:  .asciz "Failed to load ROM!"
str_toast_ss_ok:     .asciz "State saved!"
str_toast_ss_fail:   .asciz "State save failed!"
str_toast_ls_ok:     .asciz "State loaded!"
str_toast_ls_fail:   .asciz "No save state found!"
str_toast_shot_ok:   .asciz "Screenshot saved!"
str_toast_shot_fail: .asciz "Screenshot failed!"
str_toast_theme_d:   .asciz "Appearance: Dark"
str_toast_theme_l:   .asciz "Appearance: Light"
str_toast_spd100:    .asciz "Speed: 100%"
str_toast_spd50:     .asciz "Speed: 50%"
str_toast_spd25:     .asciz "Speed: 25%"
str_toast_tas_rec:   .asciz "TAS recording started"
str_toast_tas_saved: .asciz "TAS movie saved!"
str_toast_tas_play:  .asciz "TAS playback started"
str_toast_tas_done:  .asciz "TAS playback complete"
str_toast_tas_none:  .asciz "No TAS movie found!"
str_toast_slot:      .asciz "Save slot updated"

ss_rel_pfx:          .asciz "/SaveState/milogb_slot"
ss_sfx:              .asciz ".sav"
shot_rel_pfx:        .asciz "/Screenshots/shot_"
shot_sfx:            .asciz ".ppm"
tas_rel_path:        .asciz "/TAS/milogb_tas.bin"
tas_magic:           .ascii "MGBTAS1\0"

.bss
.align 8
ss_buf:              .space 0x14000     # 80 KB (matches GB_STATE_SIZE)
tas_hdr:             .space 16
tas_buf:             .space UI_TAS_MAX_FRAMES
feat_path:           .space 320

.text
.global ui_toast
.global ui_save_state
.global ui_load_state
.global ui_take_screenshot
.global ui_tas_toggle_rec
.global ui_tas_start_play
.global ui_tas_step_frame

ui_toast:
    mov     dword ptr [rdi + UI_TOAST_FRAMES], 120
    lea     rdx, [rdi + UI_TOAST_BUF]
    xor     ecx, ecx
1:  mov     al, byte ptr [rsi + rcx]
    mov     byte ptr [rdx + rcx], al
    test    al, al
    jz      2f
    inc     ecx
    cmp     ecx, 62
    jl      1b
    mov     byte ptr [rdx + rcx], 0
2:  ret

# Build "<data_dir>/SaveState/milogb_slot<N>.sav" in feat_path
build_ss_path:
    mov     rdi, r12
    lea     rsi, [rip + feat_path]
    lea     rdx, [rip + ss_rel_pfx]
    call    ui_build_data_path
    # Advance to NUL
    lea     rdi, [rip + feat_path]
1:  cmp     byte ptr [rdi], 0
    je      2f
    inc     rdi
    jmp     1b
2:  mov     eax, dword ptr [r12 + UI_SAVE_SLOT]
    cmp     eax, 1
    jge     3f
    mov     eax, 1
3:  cmp     eax, 5
    jle     4f
    mov     eax, 5
4:  add     al, '0'
    mov     byte ptr [rdi], al
    inc     rdi
    lea     rsi, [rip + ss_sfx]
    mov     ecx, 5
    rep     movsb
    ret

ui_save_state:
    push    rbx
    push    r12
    mov     r12, rdi
    cmp     byte ptr [r12 + UI_ROM_LOADED], 0
    je      .ss_fail
    mov     rdi, qword ptr [r12 + UI_GB]
    test    rdi, rdi
    jz      .ss_fail
    lea     rsi, [rip + ss_buf]
    mov     edx, 0x14000
    call    milogb_save_state
    test    eax, eax
    jnz     .ss_fail

    call    build_ss_path
    mov     eax, SYS_OPEN
    lea     rdi, [rip + feat_path]
    mov     esi, (O_WRONLY | O_CREAT | O_TRUNC)
    mov     edx, FILE_MODE_644
    syscall
    test    rax, rax
    js      .ss_fail
    mov     ebx, eax

    mov     eax, SYS_WRITE
    mov     edi, ebx
    lea     rsi, [rip + ss_buf]
    mov     edx, 0x14000
    syscall
    push    rax
    mov     eax, SYS_CLOSE
    mov     edi, ebx
    syscall
    pop     rax
    cmp     rax, 0x14000
    jne     .ss_fail

    mov     rdi, r12
    lea     rsi, [rip + str_toast_ss_ok]
    call    ui_toast
    xor     eax, eax
    pop     r12
    pop     rbx
    ret
.ss_fail:
    mov     rdi, r12
    lea     rsi, [rip + str_toast_ss_fail]
    call    ui_toast
    mov     eax, -1
    pop     r12
    pop     rbx
    ret

ui_load_state:
    push    rbx
    push    r12
    mov     r12, rdi
    cmp     byte ptr [r12 + UI_ROM_LOADED], 0
    je      .ls_fail
    mov     rdi, qword ptr [r12 + UI_GB]
    test    rdi, rdi
    jz      .ls_fail

    call    build_ss_path
    mov     eax, SYS_OPEN
    lea     rdi, [rip + feat_path]
    mov     esi, O_RDONLY
    xor     edx, edx
    syscall
    test    rax, rax
    js      .ls_fail
    mov     ebx, eax

    mov     eax, SYS_READ
    mov     edi, ebx
    lea     rsi, [rip + ss_buf]
    mov     edx, 0x14000
    syscall
    push    rax
    mov     eax, SYS_CLOSE
    mov     edi, ebx
    syscall
    pop     rax
    cmp     rax, 0x14000
    jne     .ls_fail

    mov     rdi, qword ptr [r12 + UI_GB]
    lea     rsi, [rip + ss_buf]
    mov     edx, 0x14000
    call    milogb_load_state
    test    eax, eax
    jnz     .ls_fail

    mov     rdi, r12
    lea     rsi, [rip + str_toast_ls_ok]
    call    ui_toast
    xor     eax, eax
    pop     r12
    pop     rbx
    ret
.ls_fail:
    mov     rdi, r12
    lea     rsi, [rip + str_toast_ls_fail]
    call    ui_toast
    mov     eax, -1
    pop     r12
    pop     rbx
    ret

ui_take_screenshot:
    push    r12
    mov     r12, rdi
    mov     eax, dword ptr [r12 + UI_SHOT_COUNTER]
    test    eax, eax
    jnz     1f
    mov     eax, 1
1:  mov     r8d, eax
    inc     eax
    mov     dword ptr [r12 + UI_SHOT_COUNTER], eax

    push    r8
    mov     rdi, r12
    lea     rsi, [rip + feat_path]
    lea     rdx, [rip + shot_rel_pfx]
    call    ui_build_data_path
    pop     r8

    lea     rdi, [rip + feat_path]
2:  cmp     byte ptr [rdi], 0
    je      3f
    inc     rdi
    jmp     2b
3:
    mov     eax, r8d
    xor     edx, edx
    mov     ecx, 1000
    div     ecx
    add     al, '0'
    mov     byte ptr [rdi], al
    inc     rdi
    mov     eax, edx
    xor     edx, edx
    mov     ecx, 100
    div     ecx
    add     al, '0'
    mov     byte ptr [rdi], al
    inc     rdi
    mov     eax, edx
    xor     edx, edx
    mov     ecx, 10
    div     ecx
    add     al, '0'
    mov     byte ptr [rdi], al
    inc     rdi
    add     dl, '0'
    mov     byte ptr [rdi], dl
    inc     rdi
    lea     rsi, [rip + shot_sfx]
    mov     ecx, 5
    rep     movsb

    mov     rdi, r12
    lea     rsi, [rip + feat_path]
    call    ui_dump_ppm
    test    eax, eax
    jnz     .sh_fail
    mov     rdi, r12
    lea     rsi, [rip + str_toast_shot_ok]
    call    ui_toast
    xor     eax, eax
    pop     r12
    ret
.sh_fail:
    mov     rdi, r12
    lea     rsi, [rip + str_toast_shot_fail]
    call    ui_toast
    mov     eax, -1
    pop     r12
    ret

ui_tas_toggle_rec:
    push    rbx
    push    r12
    mov     r12, rdi
    cmp     dword ptr [r12 + UI_TAS_MODE], 1
    je      .tas_stop_save
    mov     dword ptr [r12 + UI_TAS_MODE], 1
    mov     dword ptr [r12 + UI_TAS_CURSOR], 0
    mov     dword ptr [r12 + UI_TAS_COUNT], 0
    mov     rdi, r12
    lea     rsi, [rip + str_toast_tas_rec]
    call    ui_toast
    pop     r12
    pop     rbx
    ret
.tas_stop_save:
    mov     dword ptr [r12 + UI_TAS_MODE], 0
    lea     rdi, [rip + tas_hdr]
    lea     rsi, [rip + tas_magic]
    mov     ecx, 8
    rep     movsb
    mov     eax, dword ptr [r12 + UI_TAS_COUNT]
    mov     dword ptr [rip + tas_hdr + 8], eax
    mov     dword ptr [rip + tas_hdr + 12], 0

    mov     rdi, r12
    lea     rsi, [rip + feat_path]
    lea     rdx, [rip + tas_rel_path]
    call    ui_build_data_path

    mov     eax, SYS_OPEN
    lea     rdi, [rip + feat_path]
    mov     esi, (O_WRONLY | O_CREAT | O_TRUNC)
    mov     edx, FILE_MODE_644
    syscall
    test    rax, rax
    js      .tas_saved_msg
    mov     ebx, eax
    mov     eax, SYS_WRITE
    mov     edi, ebx
    lea     rsi, [rip + tas_hdr]
    mov     edx, 16
    syscall
    mov     edx, dword ptr [r12 + UI_TAS_COUNT]
    test    edx, edx
    jz      1f
    mov     eax, SYS_WRITE
    mov     edi, ebx
    lea     rsi, [rip + tas_buf]
    syscall
1:  mov     eax, SYS_CLOSE
    mov     edi, ebx
    syscall
.tas_saved_msg:
    mov     rdi, r12
    lea     rsi, [rip + str_toast_tas_saved]
    call    ui_toast
    pop     r12
    pop     rbx
    ret

ui_tas_start_play:
    push    rbx
    push    r12
    mov     r12, rdi
    mov     rdi, r12
    lea     rsi, [rip + feat_path]
    lea     rdx, [rip + tas_rel_path]
    call    ui_build_data_path

    mov     eax, SYS_OPEN
    lea     rdi, [rip + feat_path]
    mov     esi, O_RDONLY
    xor     edx, edx
    syscall
    test    rax, rax
    js      .tas_no_file
    mov     ebx, eax
    mov     eax, SYS_READ
    mov     edi, ebx
    lea     rsi, [rip + tas_hdr]
    mov     edx, 16
    syscall
    cmp     rax, 16
    jne     .tas_close_none
    mov     eax, dword ptr [rip + tas_hdr + 8]
    cmp     eax, UI_TAS_MAX_FRAMES
    jbe     1f
    mov     eax, UI_TAS_MAX_FRAMES
1:  mov     dword ptr [r12 + UI_TAS_COUNT], eax
    mov     dword ptr [r12 + UI_TAS_CURSOR], 0
    mov     edx, eax
    test    edx, edx
    jz      2f
    mov     eax, SYS_READ
    mov     edi, ebx
    lea     rsi, [rip + tas_buf]
    syscall
2:  mov     eax, SYS_CLOSE
    mov     edi, ebx
    syscall
    mov     dword ptr [r12 + UI_TAS_MODE], 2
    mov     rdi, r12
    lea     rsi, [rip + str_toast_tas_play]
    call    ui_toast
    pop     r12
    pop     rbx
    ret
.tas_close_none:
    mov     eax, SYS_CLOSE
    mov     edi, ebx
    syscall
.tas_no_file:
    mov     rdi, r12
    lea     rsi, [rip + str_toast_tas_none]
    call    ui_toast
    pop     r12
    pop     rbx
    ret

ui_tas_step_frame:
    mov     eax, dword ptr [rdi + UI_TAS_MODE]
    cmp     eax, 1
    je      .ts_rec
    cmp     eax, 2
    je      .ts_play
    ret
.ts_rec:
    mov     ecx, dword ptr [rdi + UI_TAS_COUNT]
    cmp     ecx, UI_TAS_MAX_FRAMES
    jae     1f
    movzx   edx, byte ptr [rdi + UI_JOYPAD]
    lea     rsi, [rip + tas_buf]
    mov     byte ptr [rsi + rcx], dl
    inc     ecx
    mov     dword ptr [rdi + UI_TAS_COUNT], ecx
1:  ret
.ts_play:
    mov     ecx, dword ptr [rdi + UI_TAS_CURSOR]
    cmp     ecx, dword ptr [rdi + UI_TAS_COUNT]
    jae     .ts_done
    lea     rsi, [rip + tas_buf]
    movzx   edx, byte ptr [rsi + rcx]
    mov     byte ptr [rdi + UI_JOYPAD], dl
    inc     ecx
    mov     dword ptr [rdi + UI_TAS_CURSOR], ecx
    ret
.ts_done:
    mov     dword ptr [rdi + UI_TAS_MODE], 0
    lea     rsi, [rip + str_toast_tas_done]
    call    ui_toast
    ret
