.intel_syntax noprefix
.include "core/defs.inc"
.include "frontend/ui/ui_defs.inc"

# ==============================================================================
# MiloGB UI — Extended Frontend Features (Pure x86-64 GAS, Zero Dependencies)
# All files saved inside $HOME/.local/share/HodgkinsStudios/MiloGB/:
#   - SaveState/milogb_slot<1..5>.sav
#   - Screenshots/shot_XXXX.ppm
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
str_toast_slot:      .asciz "Save slot updated"

ss_rel_pfx:          .asciz "/SaveState/milogb_slot"
ss_sfx:              .asciz ".sav"
shot_rel_pfx:        .asciz "/Screenshots/shot_"
shot_sfx:            .asciz ".ppm"

.bss
.align 8
ss_buf:              .space 0x14001     # 80 KB plus trailing-byte check (matches GB_STATE_SIZE)
feat_path:           .space 320

.text
.global ui_toast
.global ui_save_state
.global ui_load_state
.global ui_take_screenshot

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
    lea     rdi,[rip+feat_path]
    lea     rsi,[rip+ss_buf]
    mov     edx,GB_STATE_SIZE
    call    ui_write_atomic
    test    eax,eax
    jnz     .ss_fail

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
    lea     rdi,[rip+feat_path]
    lea     rsi,[rip+ss_buf]
    mov     edx,GB_STATE_SIZE+1
    call    ui_read_bounded
    cmp     eax,GB_STATE_SIZE
    jne     .ls_fail
    mov     rdi,qword ptr [r12+UI_GB]
    lea     rsi,[rip+ss_buf]
    # Old slots have no ROM hash, so enforce documented same-cartridge use
    # and reject incompatible ROM size/mapper metadata and oversized PCM.
    mov     rax,qword ptr [rdi+GB_ROM_SIZE]
    cmp     rax,qword ptr [rsi+GB_ROM_SIZE]
    jne     .ls_fail
    mov     al,byte ptr [rdi+GB_MBC_TYPE]
    cmp     al,byte ptr [rsi+GB_MBC_TYPE]
    jne     .ls_fail
    mov al,byte ptr [rdi+GB_RAM_SIZE_CODE]
    cmp al,byte ptr [rsi+GB_RAM_SIZE_CODE]
    jne .ls_fail
    mov al,byte ptr [rdi+GB_IS_MBC1M]
    cmp al,byte ptr [rsi+GB_IS_MBC1M]
    jne .ls_fail
    cmp byte ptr [rsi+GB_PPU_MODE],3
    ja .ls_fail
    cmp byte ptr [rsi+GB_APU_FS_STEP],7
    ja .ls_fail
    cmp     word ptr [rsi+GB_APU_BUF_COUNT],DMG_AUDIO_MAX_SAMPLES
    ja      .ls_fail
    mov     edx,GB_STATE_SIZE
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

