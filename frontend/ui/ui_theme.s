.intel_syntax noprefix
.include "core/defs.inc"
.include "frontend/ui/ui_defs.inc"

# ==============================================================================
# MiloGB Desktop UI Chrome (Styled after MiloSMS / CipherSMS Desktop UI)
# Menus: File | Config | Emulation | View | Help
# Cascading submenus: Save State Slot > (1..5), Speed > (100/50/25%)
# 100% Pure x86-64 GAS Assembly, Zero External Dependencies.
# ==============================================================================

.section .rodata
# Exact MiloSMS / CipherSMS Dark Theme (13 x uint32 0x00RRGGBB)
theme_dark:
    .long 0x00202020    # 0  surface
    .long 0x00292929    # 4  panel
    .long 0x00232323    # 8  field
    .long 0x00414141    # 12 border
    .long 0x00343434    # 16 hover
    .long 0x00314458    # 20 selected
    .long 0x007CA9DE    # 24 accent
    .long 0x00EEEEEE    # 28 text
    .long 0x00B2B7BD    # 32 secondary
    .long 0x007EC69B    # 36 success
    .long 0x00E0B96F    # 40 warning
    .long 0x00F07D7D    # 44 danger
    .long 0x00FFFFFF    # 48 on_accent

# Exact MiloSMS / CipherSMS Light Theme (13 x uint32 0x00RRGGBB)
theme_light:
    .long 0x00F5F5F5    # 0  surface
    .long 0x00FFFFFF    # 4  panel
    .long 0x00FAFAFA    # 8  field
    .long 0x00D1D3D6    # 12 border
    .long 0x00E9EDF2    # 16 hover
    .long 0x00DCE8F5    # 20 selected
    .long 0x00356CAD    # 24 accent
    .long 0x00252525    # 28 text
    .long 0x00555A60    # 32 secondary
    .long 0x00227046    # 36 success
    .long 0x008B5C19    # 40 warning
    .long 0x00A52F2F    # 44 danger
    .long 0x00FFFFFF    # 48 on_accent

# Top menu bar titles (Settings removed, Config added beside File)
str_m0: .asciz "File"
str_m1: .asciz "Config"
str_m2: .asciz "Emulation"
str_m3: .asciz "View"
str_m4: .asciz "Help"

# File menu (3 items: Open ROM, Reset, Quit)
str_f_open:   .asciz "Open ROM...        F1"
str_f_reset:  .asciz "Reset              F3"
str_f_quit:   .asciz "Quit                Q"

# Config menu (1 item: Input...)
str_c_input:  .asciz "Input..."

# Emulation menu (7 items: Mute first, Pause, Reset, Save, Load, Save State Slot >, Speed >)
str_e_mute:   .asciz "Mute                M"
str_e_pause:  .asciz "Pause / Resume     F5"
str_e_reset:  .asciz "Reset              F3"
str_e_save:   .asciz "Save State"
str_e_load:   .asciz "Load State"
str_e_slot:   .asciz "Save State Slot     >"
str_e_spd:    .asciz "Speed               >"

# Cascading Submenu: Save State Slot (5 items)
str_s1:       .asciz "Slot 1"
str_s2:       .asciz "Slot 2"
str_s3:       .asciz "Slot 3"
str_s4:       .asciz "Slot 4"
str_s5:       .asciz "Slot 5"

# Cascading Submenu: Speed (3 items)
str_sp100:    .asciz "100%"
str_sp50:     .asciz "50%"
str_sp25:     .asciz "25%"

# View menu (6 items: Show status bar, Theme Dark/Light, Windowed/Fullscreen, Screenshot)
str_v_stat:   .asciz "Show status bar"
str_v_dark:   .asciz "Theme: Dark"
str_v_light:  .asciz "Theme: Light"
str_v_win:    .asciz "Windowed"
str_v_full:   .asciz "Fullscreen        ESC"
str_v_shot:   .asciz "Screenshot         F9"


# Help menu (2 items)
str_h_keys:   .asciz "Keyboard shortcuts"
str_h_about:  .asciz "About MiloGB"

# Welcome screen labels
str_w_title:  .asciz "MILOGB"
str_w_sub:    .asciz "Game Boy (DMG) Emulator"
str_w_asm:    .asciz "x86-64 Assembly / Linux"
str_w_btn:    .asciz "OPEN ROM..."
str_w_k1:     .asciz "F1:ROM  F3:RESET  F5:PAUSE  F6:SAVE  F8:LOAD"
str_w_k2:     .asciz "ESC:FULLSCREEN  B:REWIND  T:FAST  F9:SHOT"

# Status bar / badges
str_no_rom:   .asciz "NO ROM LOADED"
str_slot_p:   .asciz "SLOT "
str_fps_p:    .asciz "FPS:"
str_run:      .asciz "RUN"
str_paused:   .asciz "PAUSED"
str_muted:    .asciz "MUTED"
str_ff:       .asciz "2X FF"
str_rw:       .asciz "REWIND"
str_rw_end:   .asciz "OLDEST"
str_pct:      .asciz "%"
str_kbd:      .asciz "KBD"
str_pad:      .asciz "PAD"
str_chk:      .asciz "*"

# Ephemeral manual path entry
str_path_title: .asciz "OPEN ROM - FILE PATH"
str_path_help:  .asciz "ENTER ONE ABSOLUTE OR RELATIVE ROM PATH"
str_path_keys:  .asciz "CTRL+A: CLEAR   BACKSPACE: DELETE"
str_path_hint:  .asciz "ENTER: OPEN   ESC: CANCEL"
str_path_open:  .asciz "OPEN"
str_path_cancel:.asciz "CANCEL"
str_path_end:   .asciz "_"
str_path_scroll:.asciz "..."

# Shortcuts modal
str_sk_title: .asciz "DEFAULT KEYBOARD SHORTCUTS"
str_sk_1:     .asciz "ARROWS / WASD        D-PAD (REMAPPABLE)"
str_sk_2:     .asciz "Z / X                BUTTON A / B"
str_sk_3:     .asciz "ENTER / BKSP         START / SELECT"
str_sk_4:     .asciz "F1                   OPEN ROM"
str_sk_5:     .asciz "F3 / R               RESET CONSOLE"
str_sk_6:     .asciz "F5                   PAUSE / RESUME"
str_sk_7:     .asciz "F6 / F8              SAVE / LOAD STATE"
str_sk_8:     .asciz "F9                   SCREENSHOT (.PPM)"
str_sk_9:     .asciz "ESC                  WINDOWED / FULLSCREEN"
str_sk_10:    .asciz "B / T (HOLD)         REWIND / FAST FORWARD"
str_modal_ok: .asciz "ESC OR CLICK TO CLOSE"

# About modal
str_ab_title: .asciz "ABOUT MILOGB"
str_ab_1:     .asciz "MILOGB V0.1.3 - PURE X86-64 GAS"
str_ab_2:     .asciz "NO LIBC OR TOOLKIT LINKAGE"
str_ab_3:     .asciz "CORE: STATIC ASM (ZERO ELF DEPENDENCIES)"
str_ab_4:     .asciz "UI: RAW X11 / ANSI TTY (SINGLE EXECUTABLE)"
str_ab_5:     .asciz "STARTUP STUDY: 1,533 / 1,534 IMAGES"
str_ab_6:     .asciz "DATA: ~/.LOCAL/SHARE/HODGKINSSTUDIOS/MILOGB"
str_ab_7:     .asciz "CORE + DESKTOP + CLI IN ONE EXECUTABLE"

.align 8
menu_x_tbl:   .long M0_X, M1_X, M2_X, M3_X, M4_X
menu_w_tbl:   .long M0_W, M1_W, M2_W, M3_W, M4_W
menu_cnt_tbl: .long 3, 1, 7, 6, 2
menu_lbl_tbl: .quad str_m0, str_m1, str_m2, str_m3, str_m4

dd0_lbls: .quad str_f_open, str_f_reset, str_f_quit
dd1_lbls: .quad str_c_input
dd2_lbls: .quad str_e_mute, str_e_pause, str_e_reset, str_e_save, str_e_load, str_e_slot, str_e_spd
dd3_lbls: .quad str_v_stat, str_v_dark, str_v_light, str_v_win, str_v_full, str_v_shot
dd4_lbls: .quad str_h_keys, str_h_about
dd_lbl_tbl: .quad dd0_lbls, dd1_lbls, dd2_lbls, dd3_lbls, dd4_lbls

dd0_cmds: .long CMD_OPEN_ROM, CMD_RESET, CMD_QUIT
dd1_cmds: .long CMD_INPUT_CFG
dd2_cmds: .long CMD_MUTE, CMD_PAUSE, CMD_RESET, CMD_SAVE_STATE, CMD_LOAD_STATE, CMD_SUB_SLOT, CMD_SUB_SPEED
dd3_cmds: .long CMD_STATUS_BAR, CMD_THEME_DARK, CMD_THEME_LIGHT, CMD_WINDOWED, CMD_FULLSCREEN, CMD_SCREENSHOT
dd4_cmds: .long CMD_SHORTCUTS, CMD_ABOUT
dd_cmd_tbl: .quad dd0_cmds, dd1_cmds, dd2_cmds, dd3_cmds, dd4_cmds

sub_slot_lbls: .quad str_s1, str_s2, str_s3, str_s4, str_s5
sub_slot_cmds: .long CMD_SLOT1, CMD_SLOT2, CMD_SLOT3, CMD_SLOT4, CMD_SLOT5

sub_spd_lbls:  .quad str_sp100, str_sp50, str_sp25
sub_spd_cmds:  .long CMD_SPD100, CMD_SPD50, CMD_SPD25

sk_table:
    .quad str_sk_1, str_sk_2, str_sk_3, str_sk_4, str_sk_5
    .quad str_sk_6, str_sk_7, str_sk_8, str_sk_9, str_sk_10
ab_table:
    .quad str_ab_1, str_ab_2, str_ab_3, str_ab_4
    .quad str_ab_5, str_ab_6, str_ab_7

.bss
.align 16
.global ui_vp_dirty
ui_vp_dirty: .space DMG_SCREEN_H
ui_vp_previous: .space DMG_SCREEN_W*DMG_SCREEN_H
ui_vp_palette: .long 0
ui_vp_reuse: .byte 0
.align 8
ui_num_buf:   .space 16

.text
.global ui_get_theme_ptr
.global ui_draw_gb_viewport
.global ui_draw_welcome
.global ui_draw_menu_bar
.global ui_draw_desktop_status
.global ui_draw_path_entry
.global ui_draw_shortcuts_modal
.global ui_draw_about_modal
.global ui_hit_menu_bar
.global ui_hit_dropdown
.global ui_hit_submenu
.global ui_hit_welcome_btn
.global ui_hit_path_buttons

ui_get_theme_ptr:
    cmp     byte ptr [rdi + UI_THEME], 0
    jne     1f
    lea     rax, [rip + theme_dark]
    ret
1:  lea     rax, [rip + theme_light]
    ret

u32_to_str:
    lea     r8, [rip + ui_num_buf + 15]
    mov     byte ptr [r8], 0
    test    eax, eax
    jnz     1f
    dec     r8
    mov     byte ptr [r8], '0'
    mov     rax, r8
    ret
1:  xor     edx, edx
    mov     ecx, 10
    div     ecx
    add     dl, '0'
    dec     r8
    mov     byte ptr [r8], dl
    test    eax, eax
    jnz     1b
    mov     rax, r8
    ret

draw_rect_outline:
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15
    mov     r12d, esi
    mov     r13d, edx
    mov     r14d, ecx
    mov     r15d, r8d
    mov     ebx, r9d
    mov     r8d, 1
    call    ui_draw_fill_rect
    mov     esi, r12d
    lea     edx, [r13d + r15d - 1]
    mov     ecx, r14d
    mov     r8d, 1
    mov     r9d, ebx
    call    ui_draw_fill_rect
    mov     esi, r12d
    mov     edx, r13d
    mov     ecx, 1
    mov     r8d, r15d
    mov     r9d, ebx
    call    ui_draw_fill_rect
    lea     esi, [r12d + r14d - 1]
    mov     edx, r13d
    mov     ecx, 1
    mov     r8d, r15d
    mov     r9d, ebx
    call    ui_draw_fill_rect
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    ret

draw_text_bold:
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15
    mov     r12, rdi
    mov     r13d, esi
    mov     r14d, edx
    mov     r15, rcx
    mov     ebx, r8d
    xor     r9d, r9d
    call    ui_draw_text
    mov     rdi, r12
    lea     esi, [r13d + 1]
    mov     edx, r14d
    mov     rcx, r15
    mov     r8d, ebx
    xor     r9d, r9d
    call    ui_draw_text
    mov     rdi, r12
    mov     esi, r13d
    lea     edx, [r14d + 1]
    mov     rcx, r15
    mov     r8d, ebx
    xor     r9d, r9d
    call    ui_draw_text
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    ret

# Returns 1 in eax if dropdown command [eax] should show active '*' checkmark
is_cmd_checked:
    cmp     eax, CMD_MUTE
    jne     1f
    cmp     dword ptr [r12 + UI_MUTED], 0
    setne   al
    movzx   eax, al
    ret
1:  cmp     eax, CMD_STATUS_BAR
    jne     2f
    movzx   eax, byte ptr [r12 + UI_SHOW_STATUS]
    ret
2:  cmp     eax, CMD_THEME_DARK
    jne     3f
    cmp     byte ptr [r12 + UI_THEME], 0
    sete    al
    movzx   eax, al
    ret
3:  cmp     eax, CMD_THEME_LIGHT
    jne     4f
    cmp     byte ptr [r12 + UI_THEME], 1
    sete    al
    movzx   eax, al
    ret
4:  cmp     eax, CMD_WINDOWED
    jne     5f
    cmp     byte ptr [r12 + UI_FULLSCREEN], 0
    sete    al
    movzx   eax, al
    ret
5:  cmp     eax, CMD_FULLSCREEN
    jne     6f
    cmp     byte ptr [r12 + UI_FULLSCREEN], 1
    sete    al
    movzx   eax, al
    ret
6:  cmp     eax, CMD_SLOT1
    jb      7f
    cmp     eax, CMD_SLOT5
    ja      7f
    sub     eax, (CMD_SLOT1 - 1)
    cmp     eax, dword ptr [r12 + UI_SAVE_SLOT]
    sete    al
    movzx   eax, al
    ret
7:  cmp     eax, CMD_SPD100
    jne     8f
    cmp     dword ptr [r12 + UI_SPEED], 100
    sete    al
    movzx   eax, al
    ret
8:  cmp     eax, CMD_SPD50
    jne     9f
    cmp     dword ptr [r12 + UI_SPEED], 50
    sete    al
    movzx   eax, al
    ret
9:  cmp     eax, CMD_SPD25
    jne     10f
    cmp     dword ptr [r12 + UI_SPEED], 25
    sete    al
    movzx   eax, al
    ret
10: xor     eax, eax
    ret

# ------------------------------------------------------------------------------
# ui_draw_gb_viewport(state [rdi], dmg_fb [rsi])
# ------------------------------------------------------------------------------
ui_draw_gb_viewport:
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15
    mov     r12, rdi
    mov     r13, rsi
    mov byte ptr [rip+ui_vp_reuse],0
    call    ui_get_theme_ptr
    mov     r14, rax

    mov ebx,dword ptr [r12+UI_SCALE]
    cmp byte ptr [r12+UI_FULLSCREEN],0
    je 1f
    mov ebx,UI_FULLSCREEN_SCALE
1:  cmp ebx,1
    jge 2f
    mov ebx,1
2:  mov eax,dword ptr [r12+UI_WIN_W]
    xor edx,edx
    mov ecx,DMG_SCREEN_W
    div ecx
    cmp ebx,eax
    cmova ebx,eax
    mov eax,dword ptr [r12+UI_WIN_H]
    sub eax,UI_MENU_BAR_H
    cmp byte ptr [r12+UI_SHOW_STATUS],0
    je 3f
    sub eax,UI_STATUS_H
3:  jle .vp_blank
    xor edx,edx
    mov ecx,DMG_SCREEN_H
    div ecx
    cmp ebx,eax
    cmova ebx,eax
    test ebx,ebx
    jz .vp_blank
    mov r15d,DMG_SCREEN_W
    imul r15d,ebx
    mov     eax, DMG_SCREEN_H
    imul    eax, ebx
    push    rax

    mov     ecx, dword ptr [r12 + UI_WIN_W]
    sub     ecx, r15d
    shr     ecx, 1
    mov     edx, dword ptr [r12 + UI_WIN_H]
    sub     edx, UI_MENU_BAR_H
    cmp     byte ptr [r12 + UI_SHOW_STATUS], 0
    je      3f
    sub     edx, UI_STATUS_H
3:  sub     edx, eax
    sar     edx, 1
    add     edx, UI_MENU_BAR_H
    mov byte ptr [r12+UI_DRAW_VIEWPORT],1
    mov dword ptr [r12+UI_VP_X],ecx
    mov dword ptr [r12+UI_VP_Y],edx
    mov dword ptr [r12+UI_VP_W],r15d
    mov dword ptr [r12+UI_VP_H],eax
    push    rcx
    push    rdx
    cmp dword ptr [r12+UI_BACKEND],UI_BACKEND_X11
    jne .vp_full_clear
    cmp dword ptr [r12+UI_MODE],UI_MODE_PLAYING
    jne .vp_full_clear
    cmp dword ptr [r12+UI_OPEN_MENU],0
    jge .vp_full_clear
    cmp byte ptr [r12+UI_XCACHE_VALID],1
    jne .vp_full_clear
    mov al,byte ptr [r12+UI_THEME]
    cmp al,byte ptr [r12+UI_XCACHE_THEME]
    jne .vp_full_clear
    mov al,byte ptr [r12+UI_SHOW_STATUS]
    cmp al,byte ptr [r12+UI_XCACHE_STATUS]
    jne .vp_full_clear
    mov rax,qword ptr [r12+UI_WIN_W]
    cmp rax,qword ptr [r12+UI_XCACHE_DIMENSIONS]
    jne .vp_full_clear
    mov rax,qword ptr [r12+UI_VP_X]
    cmp rax,qword ptr [r12+UI_XCACHE_RECT]
    jne .vp_full_clear
    mov rax,qword ptr [r12+UI_VP_W]
    cmp rax,qword ptr [r12+UI_XCACHE_RECT+8]
    jne .vp_full_clear
    # Same stable opaque scene: bars will repaint and the viewport will
    # update below. Other pixels are already exactly the background/outline.
    mov eax,dword ptr [r12+UI_PALETTE]
    and eax,3
    cmp eax,dword ptr [rip+ui_vp_palette]
    jne .vp_after_outline
    mov byte ptr [rip+ui_vp_reuse],1
    jmp .vp_after_outline
.vp_full_clear:
    call .vp_fill_background
    mov     ecx,dword ptr [r12+UI_VP_X]
    mov     edx,dword ptr [r12+UI_VP_Y]
    mov     eax,dword ptr [r12+UI_VP_H]
    mov     rdi, r12
    lea     esi, [ecx - 1]
    lea     edx, [edx - 1]
    lea     ecx, [r15d + 2]
    lea     r8d, [eax + 2]
    mov     r9d, dword ptr [r14 + 12]
    call    draw_rect_outline

.vp_after_outline:
    pop     r9
    pop     r8
    pop     r10

    mov     eax, dword ptr [r12 + UI_PALETTE]
    and     eax, 3
    mov dword ptr [rip+ui_vp_palette],eax
    shl     eax, 4
    lea     r11, [rip + ui_palettes]
    add     r11, rax

    # Expand each source row once, then copy identical vertical rows.
    mov     r14d, dword ptr [r12 + UI_WIN_W]
    imul    r9d, r14d
    add     r9d, r8d
    lea     rdi, [rip + ui_backbuf]
    lea     rdi, [rdi + r9*4]
    shl     r14d, 2                  # destination pitch
    mov     r9d, DMG_SCREEN_H
.vp_y:
    mov     r10, rdi                 # first expanded row
    mov eax,DMG_SCREEN_H
    sub eax,r9d
    lea r8,[rip+ui_vp_dirty]
    mov byte ptr [r8+rax],1
    imul ecx,eax,DMG_SCREEN_W
    lea r8,[rip+ui_vp_previous]
    add r8,rcx
    cmp byte ptr [rip+ui_vp_reuse],0
    je .vp_update_row
    mov rsi,r13
    mov rdi,r8
    mov ecx,DMG_SCREEN_W/8
    repe cmpsq
    jne .vp_update_row
    # Raw 160-byte row and palette exactly match prior valid composition.
    # Retain its pixels and signal no X11 damage, but never skip guest work.
    lea r8,[rip+ui_vp_dirty]
    mov byte ptr [r8+rax],0
    add r13,DMG_SCREEN_W
    mov eax,r14d
    imul eax,ebx
    lea rdi,[r10+rax]
    jmp .vp_next_y
.vp_update_row:
    mov rsi,r13
    mov rdi,r8
    mov ecx,DMG_SCREEN_W/8
    rep movsq
    mov rdi,r10
    mov     r8d, DMG_SCREEN_W
    cmp     ebx,3
    je      .vp_x3
    cmp     ebx,2
    je      .vp_x2
    cmp     ebx,1
    je      .vp_x1
    cmp     ebx,4
    je      .vp_x4
.vp_x:
    movzx   eax, byte ptr [r13]
    inc     r13
    and     eax, 3
    mov     eax, dword ptr [r11 + rax*4]
    mov     ecx, ebx
    rep     stosd
    dec     r8d
    jnz     .vp_x
    jmp     .vp_row_ready

# The fixed integer scales dominate normal windowed play. Expand the same
# masked palette word with direct stores, avoiding a short REP per pixel.
.macro FAST_ROW label,scale
.vp_x\label:
    movzx eax,byte ptr [r13]
    inc r13
    and eax,3
    mov eax,dword ptr [r11+rax*4]
.if \scale == 1
    mov [rdi],eax
.else
    mov ecx,eax
    shl rax,32
    or rax,rcx
    mov [rdi],rax
.if \scale == 3
    mov [rdi+8],ecx
.elseif \scale == 4
    mov [rdi+8],rax
.endif
.endif
    add rdi,4*\scale
    dec r8d
    jnz .vp_x\label
    jmp .vp_row_ready
.endm
FAST_ROW 1,1
FAST_ROW 2,2
FAST_ROW 3,3
FAST_ROW 4,4
.vp_row_ready:
    lea     rdi, [r10 + r14]
    mov     edx, ebx
    dec     edx
    jz      .vp_next_y
.vp_repeat:
    mov     r8, rdi
    mov     rsi, r10
    mov     ecx, r15d
    rep     movsd
    lea     rdi, [r8 + r14]
    dec     edx
    jnz     .vp_repeat
.vp_next_y:
    dec     r9d
    jnz     .vp_y
    jmp .vp_done
.vp_blank:
    call .vp_fill_background
    jmp .vp_done
.vp_fill_background:
    mov     rdi, r12
    xor     esi, esi
    xor     edx, edx
    mov     ecx, dword ptr [r12 + UI_WIN_W]
    mov     r8d, dword ptr [r12 + UI_WIN_H]
    mov     r9d, dword ptr [r14 + 0]
    call    ui_draw_fill_rect

    ret
.vp_done:
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    ret

# ------------------------------------------------------------------------------
# ui_draw_welcome(state [rdi])
# ------------------------------------------------------------------------------
ui_draw_welcome:
    push    rbx
    push    r12
    push    r13
    push    r14
    mov     r12, rdi
    call    ui_get_theme_ptr
    mov     r13, rax

    mov     rdi, r12
    xor     esi, esi
    xor     edx, edx
    mov     ecx, dword ptr [r12 + UI_WIN_W]
    mov     r8d, dword ptr [r12 + UI_WIN_H]
    mov     r9d, dword ptr [r13 + 0]
    call    ui_draw_fill_rect

    mov     rdi, r12
    mov     esi, 48
    mov     edx, 56
    mov     ecx, dword ptr [r12 + UI_WIN_W]
    sub     ecx, 96
    mov     r8d, dword ptr [r12 + UI_WIN_H]
    sub     r8d, 112
    mov     r9d, dword ptr [r13 + 8]
    call    ui_draw_fill_rect

    mov     rdi, r12
    mov     esi, 48
    mov     edx, 56
    mov     ecx, dword ptr [r12 + UI_WIN_W]
    sub     ecx, 96
    mov     r8d, dword ptr [r12 + UI_WIN_H]
    sub     r8d, 112
    mov     r9d, dword ptr [r13 + 12]
    call    draw_rect_outline

    mov     r14d, dword ptr [r12 + UI_WIN_W]
    shr     r14d, 1

    mov     rdi, r12
    lea     esi, [r14d - 24]
    mov     edx, 140
    lea     rcx, [rip + str_w_title]
    mov     r8d, dword ptr [r13 + 24]
    call    draw_text_bold

    mov     rdi, r12
    lea     esi, [r14d - 100]
    mov     edx, 174
    lea     rcx, [rip + str_w_sub]
    mov     r8d, dword ptr [r13 + 28]
    xor     r9d, r9d
    call    ui_draw_text

    mov     rdi, r12
    lea     esi, [r14d - 100]
    mov     edx, 198
    lea     rcx, [rip + str_w_asm]
    mov     r8d, dword ptr [r13 + 32]
    xor     r9d, r9d
    call    ui_draw_text

    lea     ebx,[r14d-WBTN_W/2]
    mov     r9d, dword ptr [r13 + 24]
    mov     eax, dword ptr [r12 + UI_MOUSE_X]
    cmp     eax,ebx
    jl      .wb_nh
    lea     ecx,[ebx+WBTN_W]
    cmp     eax,ecx
    jge     .wb_nh
    mov     eax, dword ptr [r12 + UI_MOUSE_Y]
    cmp     eax, WBTN_Y
    jl      .wb_nh
    cmp     eax, (WBTN_Y + WBTN_H)
    jge     .wb_nh
    mov     r9d, dword ptr [r13 + 20]
.wb_nh:
    mov     rdi, r12
    mov     esi,ebx
    mov     edx, WBTN_Y
    mov     ecx, WBTN_W
    mov     r8d, WBTN_H
    call    ui_draw_fill_rect

    mov     rdi, r12
    mov     esi,ebx
    mov     edx, WBTN_Y
    mov     ecx, WBTN_W
    mov     r8d, WBTN_H
    mov     r9d, dword ptr [r13 + 24]
    call    draw_rect_outline

    mov     rdi, r12
    lea     esi,[ebx+38]
    mov     edx, (WBTN_Y + 14)
    lea     rcx, [rip + str_w_btn]
    mov     r8d, dword ptr [r13 + 48]
    xor     r9d, r9d
    call    ui_draw_text

    mov     rdi, r12
    lea     esi, [r14d - 172]
    mov     edx, 356
    lea     rcx, [rip + str_w_k1]
    mov     r8d, dword ptr [r13 + 32]
    xor     r9d, r9d
    call    ui_draw_text

    mov     rdi, r12
    lea     esi, [r14d - 160]
    mov     edx, 376
    lea     rcx, [rip + str_w_k2]
    mov     r8d, dword ptr [r13 + 32]
    xor     r9d, r9d
    call    ui_draw_text

    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    ret

# ------------------------------------------------------------------------------
# ui_draw_menu_bar(state [rdi]) — Top bar + open dropdown + cascading submenu
# ------------------------------------------------------------------------------
ui_draw_menu_bar:
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15
    mov     r12, rdi
    call    ui_get_theme_ptr
    mov     r13, rax

    mov     rdi, r12
    xor     esi, esi
    xor     edx, edx
    mov     ecx, dword ptr [r12 + UI_WIN_W]
    mov     r8d, UI_MENU_BAR_H
    mov     r9d, dword ptr [r13 + 4]
    call    ui_draw_fill_rect

    mov     rdi, r12
    xor     esi, esi
    mov     edx, (UI_MENU_BAR_H - 1)
    mov     ecx, dword ptr [r12 + UI_WIN_W]
    mov     r8d, 1
    mov     r9d, dword ptr [r13 + 12]
    call    ui_draw_fill_rect

    xor     ebx, ebx
.mb_loop:
    cmp     ebx, 5
    jge     .mb_badges
    lea     rax, [rip + menu_x_tbl]
    mov     r14d, dword ptr [rax + rbx*4]
    lea     rax, [rip + menu_w_tbl]
    mov     r15d, dword ptr [rax + rbx*4]
    cmp     ebx, dword ptr [r12 + UI_OPEN_MENU]
    jne     .mb_hov
    mov     r9d, dword ptr [r13 + 20]
    jmp     .mb_bg
.mb_hov:
    cmp     ebx, dword ptr [r12 + UI_HOVER_MENU]
    jne     .mb_lbl
    mov     r9d, dword ptr [r13 + 16]
.mb_bg:
    mov     rdi, r12
    mov     esi, r14d
    mov     edx, 3
    mov     ecx, r15d
    mov     r8d, (UI_MENU_BAR_H - 6)
    call    ui_draw_fill_rect
.mb_lbl:
    lea     rax, [rip + menu_lbl_tbl]
    mov     rcx, qword ptr [rax + rbx*8]
    mov     rdi, r12
    lea     esi, [r14d + 8]
    mov     edx, 10
    mov     r8d, dword ptr [r13 + 28]
    xor     r9d, r9d
    call    ui_draw_text
    inc     ebx
    jmp     .mb_loop

.mb_badges:
    mov     r14d, dword ptr [r12 + UI_WIN_W]
    sub     r14d, 34
    # Active device badge (KBD / PAD)
    lea     rcx, [rip + str_kbd]
    mov     r8d, dword ptr [r13 + 32]
    cmp     byte ptr [r12 + UI_ACTIVE_DEV], 0
    je      1f
    lea     rcx, [rip + str_pad]
    mov     r8d, dword ptr [r13 + 36]
1:  mov     rdi, r12
    mov     esi, r14d
    mov     edx, 10
    xor     r9d, r9d
    call    ui_draw_text
    sub     r14d, 40

    cmp     byte ptr [r12+UI_TRANSPORT],TRANS_REVERSE
    jne     .badge_fast
    lea     rcx,[rip+str_rw]
    call    ui_history_count
    test    eax,eax
    jnz     .badge_transport
    lea     rcx,[rip+str_rw_end]
    jmp     .badge_transport
.badge_fast:
    cmp     byte ptr [r12+UI_TRANSPORT],TRANS_FAST
    jne     2f
    lea     rcx,[rip+str_ff]
.badge_transport:
    mov     rdi,r12
    sub     r14d,26
    mov     esi,r14d
    mov     edx,10
    mov     r8d,dword ptr [r13+40]
    xor     r9d,r9d
    call    ui_draw_text
    sub     r14d,50
2:  cmp     dword ptr [r12 + UI_MUTED], 0
    je      5f
    mov     rdi, r12
    mov     esi, r14d
    mov     edx, 10
    lea     rcx, [rip + str_muted]
    mov     r8d, dword ptr [r13 + 44]
    xor     r9d, r9d
    call    ui_draw_text

5:  # Draw open dropdown card
    mov     ebx, dword ptr [r12 + UI_OPEN_MENU]
    cmp     ebx, 0
    jl      .mb_done
    cmp     ebx, 4
    jg      .mb_done

    lea     rax, [rip + menu_x_tbl]
    mov     r14d, dword ptr [rax + rbx*4]   # dx
    lea     rax, [rip + menu_cnt_tbl]
    mov     r15d, dword ptr [rax + rbx*4]   # count
    mov     eax, r15d
    imul    eax, DD_ITEM_H
    add     eax, 8

    push    rax
    mov     rdi, r12
    mov     esi, r14d
    mov     edx, UI_MENU_BAR_H
    mov     ecx, DD_W
    mov     r8d, eax
    mov     r9d, dword ptr [r13 + 4]
    call    ui_draw_fill_rect
    pop     rax
    mov     rdi, r12
    mov     esi, r14d
    mov     edx, UI_MENU_BAR_H
    mov     ecx, DD_W
    mov     r8d, eax
    mov     r9d, dword ptr [r13 + 12]
    call    draw_rect_outline

    xor     ecx, ecx
.dd_loop:
    cmp     ecx, r15d
    jge     .dd_submenu
    push    rcx
    mov     eax, ecx
    imul    eax, DD_ITEM_H
    add     eax, (UI_MENU_BAR_H + 4)        # iy
    push    rax

    cmp     ecx, dword ptr [r12 + UI_HOVER_ITEM]
    jne     .dd_chk
    mov     rdi, r12
    lea     esi, [r14d + 2]
    mov     edx, eax
    mov     ecx, (DD_W - 4)
    mov     r8d, DD_ITEM_H
    mov     r9d, dword ptr [r13 + 20]
    call    ui_draw_fill_rect

.dd_chk:
    mov     rcx, qword ptr [rsp + 8]
    lea     rax, [rip + dd_cmd_tbl]
    mov     rax, qword ptr [rax + rbx*8]
    mov     eax, dword ptr [rax + rcx*4]
    call    is_cmd_checked
    test    eax, eax
    jz      .dd_txt
    mov     rdx, qword ptr [rsp]
    add     edx, 7
    mov     rdi, r12
    lea     esi, [r14d + 6]
    lea     rcx, [rip + str_chk]
    mov     r8d, dword ptr [r13 + 36]
    xor     r9d, r9d
    call    ui_draw_text

.dd_txt:
    pop     rdx                             # iy
    pop     rcx                             # idx
    push    rcx
    lea     rax, [rip + dd_lbl_tbl]
    mov     rax, qword ptr [rax + rbx*8]
    mov     rax, qword ptr [rax + rcx*8]
    mov     rdi, r12
    lea     esi, [r14d + 18]
    add     edx, 7
    mov     rcx, rax
    mov     r8d, dword ptr [r13 + 28]
    xor     r9d, r9d
    call    ui_draw_text
    pop     rcx
    inc     ecx
    jmp     .dd_loop

.dd_submenu:
    # Cascading submenu for Emulation (menu 2): Save State Slot (100) / Speed (101)
    cmp     ebx, 2
    jne     .mb_done
    mov     eax, dword ptr [r12 + UI_OPEN_SUB]
    cmp     eax, CMD_SUB_SLOT
    je      .sub_slot
    cmp     eax, CMD_SUB_SPEED
    je      .sub_speed
    jmp     .mb_done

.sub_slot:
    mov     esi, (M2_X + DD_W - 2)          # sx
    mov     edx, (UI_MENU_BAR_H + 4 + 5 * DD_ITEM_H) # sy aligned to item 5
    mov     r15d, 5
    lea     r10, [rip + sub_slot_lbls]
    lea     r11, [rip + sub_slot_cmds]
    jmp     .draw_sub

.sub_speed:
    mov     esi, (M2_X + DD_W - 2)
    mov     edx, (UI_MENU_BAR_H + 4 + 6 * DD_ITEM_H) # sy aligned to item 6
    mov     r15d, 3
    lea     r10, [rip + sub_spd_lbls]
    lea     r11, [rip + sub_spd_cmds]

.draw_sub:
    push    rsi
    push    rdx
    push    r10
    push    r11
    mov     eax, r15d
    imul    eax, DD_ITEM_H
    add     eax, 8
    push    rax
    mov     rdi, r12
    mov     ecx, SUB_W
    mov     r8d, eax
    mov     r9d, dword ptr [r13 + 4]
    call    ui_draw_fill_rect
    pop     rax
    mov     r11, qword ptr [rsp]
    mov     r10, qword ptr [rsp + 8]
    mov     rdx, qword ptr [rsp + 16]
    mov     rsi, qword ptr [rsp + 24]
    mov     rdi, r12
    mov     ecx, SUB_W
    mov     r8d, eax
    mov     r9d, dword ptr [r13 + 12]
    call    draw_rect_outline

    xor     ecx, ecx
.ds_loop:
    cmp     ecx, r15d
    jge     .ds_end
    mov     r11, qword ptr [rsp]
    mov     r10, qword ptr [rsp + 8]
    mov     edx, dword ptr [rsp + 16]
    mov     r14d, dword ptr [rsp + 24]
    mov     eax, ecx
    imul    eax, DD_ITEM_H
    add     edx, eax
    add     edx, 4
    push    rcx
    push    rdx

    cmp     ecx, dword ptr [r12 + UI_HOVER_SUB]
    jne     .ds_chk
    mov     rdi, r12
    lea     esi, [r14d + 2]
    mov     ecx, (SUB_W - 4)
    mov     r8d, DD_ITEM_H
    mov     r9d, dword ptr [r13 + 20]
    call    ui_draw_fill_rect

.ds_chk:
    mov     rcx, qword ptr [rsp + 8]
    mov     r11, qword ptr [rsp + 16]
    mov     eax, dword ptr [r11 + rcx*4]
    call    is_cmd_checked
    test    eax, eax
    jz      .ds_txt
    mov     rdx, qword ptr [rsp]
    add     edx, 7
    mov     rdi, r12
    lea     esi, [r14d + 8]
    lea     rcx, [rip + str_chk]
    mov     r8d, dword ptr [r13 + 36]
    xor     r9d, r9d
    call    ui_draw_text

.ds_txt:
    pop     rdx
    pop     rcx
    push    rcx
    mov     r10, qword ptr [rsp + 16]
    mov     rcx, qword ptr [r10 + rcx*8]
    mov     rdi, r12
    lea     esi, [r14d + 20]
    add     edx, 7
    mov     r8d, dword ptr [r13 + 28]
    xor     r9d, r9d
    call    ui_draw_text
    pop     rcx
    inc     ecx
    jmp     .ds_loop
.ds_end:
    add     rsp, 32

.mb_done:
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    ret

# ------------------------------------------------------------------------------
# ui_draw_desktop_status(state [rdi])
# ------------------------------------------------------------------------------
ui_draw_desktop_status:
    cmp     byte ptr [rdi + UI_SHOW_STATUS], 0
    je      .ds_ret
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15
    mov     r12, rdi
    call    ui_get_theme_ptr
    mov     r13, rax

    mov     r14d, dword ptr [r12 + UI_WIN_W]
    mov     r15d, dword ptr [r12 + UI_WIN_H]
    sub     r15d, UI_STATUS_H

    mov     rdi, r12
    xor     esi, esi
    mov     edx, r15d
    mov     ecx, r14d
    mov     r8d, UI_STATUS_H
    mov     r9d, dword ptr [r13 + 4]
    call    ui_draw_fill_rect

    mov     rdi, r12
    xor     esi, esi
    mov     edx, r15d
    mov     ecx, r14d
    mov     r8d, 1
    mov     r9d, dword ptr [r13 + 12]
    call    ui_draw_fill_rect

    cmp     dword ptr [r12 + UI_TOAST_FRAMES], 0
    je      .ds_rom
    lea     rcx, [r12 + UI_TOAST_BUF]
    mov     r8d, dword ptr [r13 + 36]
    jmp     .ds_left
.ds_rom:
    cmp     byte ptr [r12 + UI_ROM_LOADED], 0
    je      .ds_none
    lea     rcx, [r12 + UI_CUR_ROM_NAME]
    mov     r8d, dword ptr [r13 + 28]
    jmp     .ds_left
.ds_none:
    lea     rcx, [rip + str_no_rom]
    mov     r8d, dword ptr [r13 + 32]
.ds_left:
    mov     rdi, r12
    mov     esi, 10
    lea     edx, [r15d + 8]
    mov     r9d,28
    call    ui_draw_text

    mov     ebx, r14d
    shr     ebx, 1
    sub     ebx, 48
    mov     rdi, r12
    mov     esi, ebx
    lea     edx, [r15d + 8]
    lea     rcx, [rip + str_slot_p]
    mov     r8d, dword ptr [r13 + 32]
    xor     r9d, r9d
    call    ui_draw_text

    mov     eax, dword ptr [r12 + UI_SAVE_SLOT]
    call    u32_to_str
    mov     rcx, rax
    mov     rdi, r12
    lea     esi, [ebx + 40]
    lea     edx, [r15d + 8]
    mov     r8d, dword ptr [r13 + 28]
    xor     r9d, r9d
    call    ui_draw_text

    mov     eax, dword ptr [r12 + UI_SPEED]
    call    u32_to_str
    mov     rcx, rax
    mov     rdi, r12
    lea     esi, [ebx + 64]
    lea     edx, [r15d + 8]
    mov     r8d, dword ptr [r13 + 32]
    xor     r9d, r9d
    call    ui_draw_text

    mov     rdi, r12
    lea     esi, [ebx + 90]
    lea     edx, [r15d + 8]
    lea     rcx, [rip + str_pct]
    mov     r8d, dword ptr [r13 + 32]
    xor     r9d, r9d
    call    ui_draw_text

    lea     ebx, [r14d - 148]
    mov     rdi, r12
    mov     esi, ebx
    lea     edx, [r15d + 8]
    lea     rcx, [rip + str_fps_p]
    mov     r8d, dword ptr [r13 + 32]
    xor     r9d, r9d
    call    ui_draw_text

    mov     eax, dword ptr [r12 + UI_FPS]
    call    u32_to_str
    mov     rcx, rax
    mov     rdi, r12
    lea     esi, [ebx + 40]
    lea     edx, [r15d + 8]
    mov     r8d, dword ptr [r13 + 40]
    xor     r9d, r9d
    call    ui_draw_text

    lea     rcx, [rip + str_run]
    mov     r8d, dword ptr [r13 + 36]
    cmp     dword ptr [r12 + UI_MODE], UI_MODE_PAUSE
    jne     1f
    lea     rcx, [rip + str_paused]
    mov     r8d, dword ptr [r13 + 40]
1:  mov     rdi, r12
    lea     esi, [r14d - 56]
    lea     edx, [r15d + 8]
    xor     r9d, r9d
    call    ui_draw_text

    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
.ds_ret:
    ret

# Ephemeral file path only; no directory listing or saved collection.
ui_draw_path_entry:
    push rbx
    push r12
    push r13
    push r14
    mov r12,rdi
    call ui_get_theme_ptr
    mov r13,rax
    mov r14d,dword ptr [r12+UI_WIN_W]
    mov rdi,r12
    xor esi,esi
    xor edx,edx
    mov ecx,r14d
    mov r8d,dword ptr [r12+UI_WIN_H]
    mov r9d,dword ptr [r13]
    call ui_draw_fill_rect
    mov rdi,r12
    mov esi,48
    mov edx,100
    lea ecx,[r14d-96]
    mov r8d,250
    mov r9d,dword ptr [r13+4]
    call ui_draw_fill_rect
    mov rdi,r12
    mov esi,72
    mov edx,120
    lea rcx,[rip+str_path_title]
    mov r8d,dword ptr [r13+24]
    xor r9d,r9d
    call ui_draw_text
    mov rdi,r12
    mov esi,72
    mov edx,150
    lea rcx,[rip+str_path_help]
    mov r8d,dword ptr [r13+28]
    xor r9d,r9d
    call ui_draw_text
    mov rdi,r12
    mov esi,72
    mov edx,180
    lea ecx,[r14d-144]
    mov r8d,36
    mov r9d,dword ptr [r13+8]
    call ui_draw_fill_rect
    mov ebx,r14d
    sub ebx,168
    shr ebx,3
    mov eax,dword ptr [r12+UI_PATH_LEN]
    cmp eax,ebx
    jbe .path_all
    # A long path scrolls its left portion out of view; indicate this
    # without altering the exact bytes that are passed to open().
    mov rdi,r12
    mov esi,82
    mov edx,193
    lea rcx,[rip+str_path_scroll]
    mov r8d,dword ptr [r13+32]
    xor r9d,r9d
    call ui_draw_text
    sub ebx,3
    mov eax,dword ptr [r12+UI_PATH_LEN]
    sub eax,ebx
    lea rcx,[r12+UI_PATH_BUF+rax]
    mov esi,106
    push rsi
    jmp .path_print
.path_all:
    lea rcx,[r12+UI_PATH_BUF]
    mov esi,82
    push rsi
.path_print:
    mov rdi,r12
    mov edx,193
    mov r8d,dword ptr [r13+28]
    mov r9d,ebx
    call ui_draw_path_text
    pop rsi
    mov eax,dword ptr [r12+UI_PATH_LEN]
    cmp eax,ebx
    cmova eax,ebx
    lea esi,[rsi+rax*8]
    mov rdi,r12
    mov edx,193
    lea rcx,[rip+str_path_end]
    mov r8d,dword ptr [r13+24]
    xor r9d,r9d
    call ui_draw_text
    mov rdi,r12
    mov esi,72
    mov edx,226
    lea rcx,[rip+str_path_keys]
    mov r8d,dword ptr [r13+32]
    xor r9d,r9d
    call ui_draw_text
    mov ebx,r14d
    shr ebx,1
    mov rdi,r12
    lea esi,[ebx-120]
    mov edx,260
    mov ecx,112
    mov r8d,36
    mov r9d,dword ptr [r13+24]
    call ui_draw_fill_rect
    mov rdi,r12
    lea esi,[ebx-80]
    mov edx,273
    lea rcx,[rip+str_path_open]
    mov r8d,dword ptr [r13+48]
    xor r9d,r9d
    call ui_draw_text
    mov rdi,r12
    lea esi,[ebx+8]
    mov edx,260
    mov ecx,112
    mov r8d,36
    mov r9d,dword ptr [r13+16]
    call ui_draw_fill_rect
    mov rdi,r12
    lea esi,[ebx+40]
    mov edx,273
    lea rcx,[rip+str_path_cancel]
    mov r8d,dword ptr [r13+28]
    xor r9d,r9d
    call ui_draw_text
    mov rdi,r12
    mov esi,72
    mov edx,315
    lea rcx,[rip+str_path_hint]
    mov r8d,dword ptr [r13+32]
    xor r9d,r9d
    call ui_draw_text
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

# ------------------------------------------------------------------------------
# Modals: Shortcuts & About
# ------------------------------------------------------------------------------
ui_draw_shortcuts_modal:
    push    rbx
    push    r12
    push    r13
    mov     r12, rdi
    call    ui_get_theme_ptr
    mov     r13, rax
    mov     rdi, r12
    mov     esi, 96
    mov     edx, 70
    mov     ecx, 448
    mov     r8d, 310
    mov     r9d, dword ptr [r13 + 4]
    call    ui_draw_fill_rect
    mov     rdi, r12
    mov     esi, 96
    mov     edx, 70
    mov     ecx, 448
    mov     r8d, 310
    mov     r9d, dword ptr [r13 + 24]
    call    draw_rect_outline
    mov     rdi, r12
    mov     esi, 116
    mov     edx, 86
    lea     rcx, [rip + str_sk_title]
    mov     r8d, dword ptr [r13 + 24]
    xor     r9d, r9d
    call    ui_draw_text
    lea     rbx, [rip + sk_table]
    xor     r10d, r10d
1:  cmp     r10d, 10
    jge     2f
    push    r10
    mov     rcx, qword ptr [rbx + r10*8]
    mov     edx, r10d
    imul    edx, 20
    add     edx, 118
    mov     rdi, r12
    mov     esi, 116
    mov     r8d, dword ptr [r13 + 28]
    xor     r9d, r9d
    call    ui_draw_text
    pop     r10
    inc     r10d
    jmp     1b
2:  mov     rdi, r12
    mov     esi, 240
    mov     edx, 352
    lea     rcx, [rip + str_modal_ok]
    mov     r8d, dword ptr [r13 + 32]
    xor     r9d, r9d
    call    ui_draw_text
    pop     r13
    pop     r12
    pop     rbx
    ret

ui_draw_about_modal:
    push    rbx
    push    r12
    push    r13
    mov     r12, rdi
    call    ui_get_theme_ptr
    mov     r13, rax
    mov     rdi, r12
    mov     esi, 100
    mov     edx, 90
    mov     ecx, 440
    mov     r8d, 260
    mov     r9d, dword ptr [r13 + 4]
    call    ui_draw_fill_rect
    mov     rdi, r12
    mov     esi, 100
    mov     edx, 90
    mov     ecx, 440
    mov     r8d, 260
    mov     r9d, dword ptr [r13 + 24]
    call    draw_rect_outline
    mov     rdi, r12
    mov     esi, 120
    mov     edx, 108
    lea     rcx, [rip + str_ab_title]
    mov     r8d, dword ptr [r13 + 24]
    xor     r9d, r9d
    call    ui_draw_text
    lea     rbx, [rip + ab_table]
    xor     r10d, r10d
1:  cmp     r10d, 7
    jge     2f
    push    r10
    mov     rcx, qword ptr [rbx + r10*8]
    mov     edx, r10d
    imul    edx, 24
    add     edx, 140
    mov     rdi, r12
    mov     esi, 120
    mov     r8d, dword ptr [r13 + 28]
    xor     r9d, r9d
    call    ui_draw_text
    pop     r10
    inc     r10d
    jmp     1b
2:  mov     rdi, r12
    mov     esi, 236
    mov     edx, 322
    lea     rcx, [rip + str_modal_ok]
    mov     r8d, dword ptr [r13 + 32]
    xor     r9d, r9d
    call    ui_draw_text
    pop     r13
    pop     r12
    pop     rbx
    ret

# ------------------------------------------------------------------------------
# Hit-testing helpers
# ------------------------------------------------------------------------------
ui_hit_menu_bar:
    cmp     esi, 0
    jl      .hmb_no
    cmp     esi, UI_MENU_BAR_H
    jge     .hmb_no
    lea     r8, [rip + menu_x_tbl]
    lea     r9, [rip + menu_w_tbl]
    xor     ecx, ecx
1:  cmp     ecx, 5
    jge     .hmb_no
    mov     eax, dword ptr [r8 + rcx*4]
    cmp     edi, eax
    jl      2f
    add     eax, dword ptr [r9 + rcx*4]
    cmp     edi, eax
    jl      .hmb_hit
2:  inc     ecx
    jmp     1b
.hmb_hit:
    mov     eax, ecx
    ret
.hmb_no:
    mov     eax, -1
    ret

ui_hit_dropdown:
    mov     dword ptr [rdi + UI_HOVER_ITEM], -1
    mov     ecx, dword ptr [rdi + UI_OPEN_MENU]
    cmp     ecx, 0
    jl      .hdd_no
    cmp     ecx, 4
    jg      .hdd_no
    lea     r8, [rip + menu_x_tbl]
    mov     r9d, dword ptr [r8 + rcx*4]
    cmp     esi, r9d
    jl      .hdd_no
    add     r9d, DD_W
    cmp     esi, r9d
    jge     .hdd_no
    lea     eax, [edx - (UI_MENU_BAR_H + 4)]
    test    eax, eax
    js      .hdd_no
    xor     edx, edx
    mov     r10d, DD_ITEM_H
    div     r10d
    lea     r8, [rip + menu_cnt_tbl]
    cmp     eax, dword ptr [r8 + rcx*4]
    jge     .hdd_no
    mov     dword ptr [rdi + UI_HOVER_ITEM], eax
    lea     r8, [rip + dd_cmd_tbl]
    mov     r8, qword ptr [r8 + rcx*8]
    mov     eax, dword ptr [r8 + rax*4]
    ret
.hdd_no:
    xor     eax, eax
    ret

# ui_hit_submenu(state [rdi], x [esi], y [edx]) -> eax (CMD_* or 0)
ui_hit_submenu:
    mov     dword ptr [rdi + UI_HOVER_SUB], -1
    cmp     dword ptr [rdi + UI_OPEN_MENU], 2
    jne     .hsm_no
    mov     ecx, dword ptr [rdi + UI_OPEN_SUB]
    cmp     ecx, CMD_SUB_SLOT
    je      .hsm_slot
    cmp     ecx, CMD_SUB_SPEED
    je      .hsm_spd
    jmp     .hsm_no
.hsm_slot:
    mov     r8d, (UI_MENU_BAR_H + 4 + 5 * DD_ITEM_H + 4)
    mov     r9d, 5
    lea     r10, [rip + sub_slot_cmds]
    jmp     .hsm_chk
.hsm_spd:
    mov     r8d, (UI_MENU_BAR_H + 4 + 6 * DD_ITEM_H + 4)
    mov     r9d, 3
    lea     r10, [rip + sub_spd_cmds]
.hsm_chk:
    cmp     esi, (M2_X + DD_W - 2)
    jl      .hsm_no
    cmp     esi, (M2_X + DD_W - 2 + SUB_W)
    jge     .hsm_no
    mov     eax, edx
    sub     eax, r8d
    js      .hsm_no
    xor     edx, edx
    mov     ecx, DD_ITEM_H
    div     ecx
    cmp     eax, r9d
    jge     .hsm_no
    mov     dword ptr [rdi + UI_HOVER_SUB], eax
    mov     eax, dword ptr [r10 + rax*4]
    ret
.hsm_no:
    xor     eax, eax
    ret

ui_hit_welcome_btn:
    mov     eax,dword ptr [rdx+UI_WIN_W]
    shr     eax,1
    sub     eax,WBTN_W/2
    cmp     edi,eax
    jl      1f
    add     eax,WBTN_W
    cmp     edi,eax
    jge     1f
    cmp     esi, WBTN_Y
    jl      1f
    cmp     esi, (WBTN_Y + WBTN_H)
    jge     1f
    mov     eax, 1
    ret
1:  xor     eax, eax
    ret

ui_hit_path_buttons:
    cmp edx,260
    jb .path_no
    cmp edx,296
    jae .path_no
    mov eax,dword ptr [rdi+UI_WIN_W]
    shr eax,1
    sub esi,eax
    cmp esi,-120
    jl .path_no
    cmp esi,-8
    jl .path_accept
    cmp esi,8
    jl .path_no
    cmp esi,120
    jge .path_no
    mov eax,UI_ACT_MENU
    ret
.path_accept:
    mov eax,UI_ACT_CONFIRM
    ret
.path_no:
    xor eax,eax
    ret
