.intel_syntax noprefix
.include "core/defs.inc"
.include "frontend/ui/ui_defs.inc"

# ==============================================================================
# MiloGB UI Software Renderer (100% Pure x86-64 GAS, Zero Dependencies)
# - 4 curated 4-shade palettes (BGRA 32-bit for X11 ZPixmap & PPM dump)
# - Nearest-neighbor integer scaler (1x..4x)
# - Filled rect, horizontal line, compact 5x7 ASCII bitmap font blitter
# - Status bar HUD, ROM Browser overlay, and Pause Menu overlay
# ==============================================================================

.section .rodata
.global ui_palettes
.global ui_palette_names

# 4 palettes x 4 shades (0x00RRGGBB = BGRA little-endian in memory)
ui_palettes:
    # 0: DMG Green
    .long 0x00E0F8D0, 0x0088C070, 0x00346856, 0x00081820
    # 1: Pocket Gray
    .long 0x00E8E8E4, 0x00A8A8A2, 0x005C5C58, 0x00181818
    # 2: Amber CRT
    .long 0x00FFD880, 0x00CC8C30, 0x00784414, 0x00201004
    # 3: Classic B&W
    .long 0x00FFFFFF, 0x00AAAAAA, 0x00555555, 0x00000000

pal_n0: .asciz "DMG"
pal_n1: .asciz "PKT"
pal_n2: .asciz "AMB"
pal_n3: .asciz "B&W"
.align 8
ui_palette_names:
    .quad pal_n0, pal_n1, pal_n2, pal_n3

lbl_browser_title: .asciz "MILOGB ROM BROWSER"
lbl_browser_hint:  .asciz "UP/DN:SELECT  ENTER:LOAD  ESC:QUIT"
lbl_no_roms:       .asciz "NO .GB/.GBC ROMS FOUND"
lbl_pause_title:   .asciz "PAUSED"
lbl_p_resume:      .asciz "RESUME"
lbl_p_reset:       .asciz "RESET ROM"
lbl_p_pal:         .asciz "PALETTE:"
lbl_p_scale:       .asciz "SCALE:"
lbl_p_mute:        .asciz "AUDIO:"
lbl_p_quit:        .asciz "ROM BROWSER / QUIT"
lbl_on:            .asciz "ON"
lbl_muted:         .asciz "MUTE"
lbl_fps_pfx:       .asciz " FPS"
lbl_x_char:        .asciz "X"
lbl_sp:            .asciz " "
lbl_arrow:         .asciz ">"
lbl_menu_hint:     .asciz "F1/ESC:MENU"

# ------------------------------------------------------------------------------
# Compact 5x7 ASCII Bitmap Font (0x20..0x5F + lowercase mapped to uppercase)
# Each glyph is 7 bytes (rows 0..6), bits 4..0 = columns left..right.
# ------------------------------------------------------------------------------
font_5x7:
    .byte 0x00,0x00,0x00,0x00,0x00,0x00,0x00  # 0x20 ' '
    .byte 0x04,0x04,0x04,0x04,0x04,0x00,0x04  # 0x21 '!'
    .byte 0x0A,0x0A,0x00,0x00,0x00,0x00,0x00  # 0x22 '"'
    .byte 0x0A,0x0A,0x1F,0x0A,0x1F,0x0A,0x0A  # 0x23 '#'
    .byte 0x04,0x0F,0x14,0x0E,0x05,0x1E,0x04  # 0x24 '$'
    .byte 0x18,0x19,0x02,0x04,0x08,0x13,0x03  # 0x25 '%'
    .byte 0x0C,0x12,0x14,0x08,0x15,0x12,0x0D  # 0x26 '&'
    .byte 0x04,0x04,0x00,0x00,0x00,0x00,0x00  # 0x27 '''
    .byte 0x02,0x04,0x08,0x08,0x08,0x04,0x02  # 0x28 '('
    .byte 0x08,0x04,0x02,0x02,0x02,0x04,0x08  # 0x29 ')'
    .byte 0x00,0x04,0x15,0x0E,0x15,0x04,0x00  # 0x2A '*'
    .byte 0x00,0x04,0x04,0x1F,0x04,0x04,0x00  # 0x2B '+'
    .byte 0x00,0x00,0x00,0x00,0x04,0x04,0x08  # 0x2C ','
    .byte 0x00,0x00,0x00,0x1F,0x00,0x00,0x00  # 0x2D '-'
    .byte 0x00,0x00,0x00,0x00,0x00,0x0C,0x0C  # 0x2E '.'
    .byte 0x01,0x01,0x02,0x04,0x08,0x10,0x10  # 0x2F '/'
    .byte 0x0E,0x11,0x13,0x15,0x19,0x11,0x0E  # 0x30 '0'
    .byte 0x04,0x0C,0x04,0x04,0x04,0x04,0x0E  # 0x31 '1'
    .byte 0x0E,0x11,0x01,0x02,0x04,0x08,0x1F  # 0x32 '2'
    .byte 0x1F,0x02,0x04,0x02,0x01,0x11,0x0E  # 0x33 '3'
    .byte 0x02,0x06,0x0A,0x12,0x1F,0x02,0x02  # 0x34 '4'
    .byte 0x1F,0x10,0x1E,0x01,0x01,0x11,0x0E  # 0x35 '5'
    .byte 0x06,0x08,0x10,0x1E,0x11,0x11,0x0E  # 0x36 '6'
    .byte 0x1F,0x01,0x02,0x04,0x08,0x08,0x08  # 0x37 '7'
    .byte 0x0E,0x11,0x11,0x0E,0x11,0x11,0x0E  # 0x38 '8'
    .byte 0x0E,0x11,0x11,0x0F,0x01,0x02,0x0C  # 0x39 '9'
    .byte 0x00,0x0C,0x0C,0x00,0x0C,0x0C,0x00  # 0x3A ':'
    .byte 0x00,0x04,0x04,0x00,0x04,0x04,0x08  # 0x3B ';'
    .byte 0x02,0x04,0x08,0x10,0x08,0x04,0x02  # 0x3C '<'
    .byte 0x00,0x00,0x1F,0x00,0x1F,0x00,0x00  # 0x3D '='
    .byte 0x08,0x04,0x02,0x01,0x02,0x04,0x08  # 0x3E '>'
    .byte 0x0E,0x11,0x01,0x02,0x04,0x00,0x04  # 0x3F '?'
    .byte 0x0E,0x11,0x17,0x15,0x17,0x10,0x0E  # 0x40 '@'
    .byte 0x0E,0x11,0x11,0x1F,0x11,0x11,0x11  # 0x41 'A'
    .byte 0x1E,0x11,0x11,0x1E,0x11,0x11,0x1E  # 0x42 'B'
    .byte 0x0E,0x11,0x10,0x10,0x10,0x11,0x0E  # 0x43 'C'
    .byte 0x1C,0x12,0x11,0x11,0x11,0x12,0x1C  # 0x44 'D'
    .byte 0x1F,0x10,0x10,0x1E,0x10,0x10,0x1F  # 0x45 'E'
    .byte 0x1F,0x10,0x10,0x1E,0x10,0x10,0x10  # 0x46 'F'
    .byte 0x0E,0x11,0x10,0x17,0x11,0x11,0x0F  # 0x47 'G'
    .byte 0x11,0x11,0x11,0x1F,0x11,0x11,0x11  # 0x48 'H'
    .byte 0x0E,0x04,0x04,0x04,0x04,0x04,0x0E  # 0x49 'I'
    .byte 0x07,0x02,0x02,0x02,0x02,0x12,0x0C  # 0x4A 'J'
    .byte 0x11,0x12,0x14,0x18,0x14,0x12,0x11  # 0x4B 'K'
    .byte 0x10,0x10,0x10,0x10,0x10,0x10,0x1F  # 0x4C 'L'
    .byte 0x11,0x1B,0x15,0x15,0x11,0x11,0x11  # 0x4D 'M'
    .byte 0x11,0x19,0x15,0x13,0x11,0x11,0x11  # 0x4E 'N'
    .byte 0x0E,0x11,0x11,0x11,0x11,0x11,0x0E  # 0x4F 'O'
    .byte 0x1E,0x11,0x11,0x1E,0x10,0x10,0x10  # 0x50 'P'
    .byte 0x0E,0x11,0x11,0x11,0x15,0x12,0x0D  # 0x51 'Q'
    .byte 0x1E,0x11,0x11,0x1E,0x14,0x12,0x11  # 0x52 'R'
    .byte 0x0F,0x10,0x10,0x0E,0x01,0x01,0x1E  # 0x53 'S'
    .byte 0x1F,0x04,0x04,0x04,0x04,0x04,0x04  # 0x54 'T'
    .byte 0x11,0x11,0x11,0x11,0x11,0x11,0x0E  # 0x55 'U'
    .byte 0x11,0x11,0x11,0x11,0x11,0x0A,0x04  # 0x56 'V'
    .byte 0x11,0x11,0x11,0x15,0x15,0x1B,0x11  # 0x57 'W'
    .byte 0x11,0x11,0x0A,0x04,0x0A,0x11,0x11  # 0x58 'X'
    .byte 0x11,0x11,0x0A,0x04,0x04,0x04,0x04  # 0x59 'Y'
    .byte 0x1F,0x01,0x02,0x04,0x08,0x10,0x1F  # 0x5A 'Z'
    .byte 0x0E,0x08,0x08,0x08,0x08,0x08,0x0E  # 0x5B '['
    .byte 0x10,0x10,0x08,0x04,0x02,0x01,0x01  # 0x5C '\'
    .byte 0x0E,0x02,0x02,0x02,0x02,0x02,0x0E  # 0x5D ']'
    .byte 0x04,0x0A,0x11,0x00,0x00,0x00,0x00  # 0x5E '^'
    .byte 0x00,0x00,0x00,0x00,0x00,0x00,0x1F  # 0x5F '_'

.bss
.global ui_backbuf
.align 16
ui_backbuf:
    .space UI_FB_MAX_BYTES
num_buf:
    .space 16

.text
.global ui_draw_fill_rect
.global ui_draw_char
.global ui_draw_text
.global ui_draw_gb_scaled
.global ui_draw_status_bar
.global ui_draw_browser
.global ui_draw_pause_menu
.global ui_dump_ppm

# ------------------------------------------------------------------------------
# ui_draw_fill_rect(state [rdi], x [esi], y [edx], w [ecx], h [r8d], color [r9d])
# ------------------------------------------------------------------------------
ui_draw_fill_rect:
    push    rbx
    push    r12
    push    r13
    push    r14
    mov     r10d, [rdi + UI_WIN_W]
    mov     r11d, [rdi + UI_WIN_H]
    # Clip x/y/w/h
    test    esi, esi
    jns     1f
    add     ecx, esi
    xor     esi, esi
1:  test    edx, edx
    jns     2f
    add     r8d, edx
    xor     edx, edx
2:  cmp     ecx, 0
    jle     .fr_done
    cmp     r8d, 0
    jle     .fr_done
    lea     eax, [esi + ecx]
    cmp     eax, r10d
    jle     3f
    mov     ecx, r10d
    sub     ecx, esi
3:  lea     eax, [edx + r8d]
    cmp     eax, r11d
    jle     4f
    mov     r8d, r11d
    sub     r8d, edx
4:  cmp     ecx, 0
    jle     .fr_done
    cmp     r8d, 0
    jle     .fr_done

    lea     r12, [rip + ui_backbuf]
    mov     r13d, edx              # cur_y
    xor     r14d, r14d             # row counter
.fr_row:
    cmp     r14d, r8d
    jae     .fr_done
    mov     eax, r13d
    imul    eax, r10d
    add     eax, esi
    lea     rbx, [r12 + rax * 4]
    push    rdi
    mov     rdi, rbx
    mov     eax, r9d
    push    rcx
    rep     stosd
    pop     rcx
    pop     rdi
    inc     r13d
    inc     r14d
    jmp     .fr_row
.fr_done:
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    ret

# ------------------------------------------------------------------------------
# ui_draw_char(state [rdi], x [esi], y [edx], ch [ecx], color [r8d])
# Draws a 5x7 glyph (6px advance). Uppercases 'a'..'z'.
# ------------------------------------------------------------------------------
ui_draw_char:
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15
    movzx   eax, cl
    cmp     eax, 'a'
    jb      1f
    cmp     eax, 'z'
    ja      1f
    sub     eax, 32
1:  cmp     eax, 0x20
    jb      .dc_done
    cmp     eax, 0x5F
    ja      2f
    jmp     3f
2:  mov     eax, '?'
3:  sub     eax, 0x20
    imul    eax, eax, 7
    lea     r12, [rip + font_5x7]
    add     r12, rax               # glyph row ptr
    lea     r13, [rip + ui_backbuf]
    mov     r14d, [rdi + UI_WIN_W]
    mov     r15d, [rdi + UI_WIN_H]
    xor     ebx, ebx               # row 0..6
.dc_row:
    cmp     ebx, 7
    jae     .dc_done
    lea     eax, [edx + ebx]
    cmp     eax, 0
    jl      .dc_next_row
    cmp     eax, r15d
    jge     .dc_done
    movzx   r9d, byte ptr [r12 + rbx]
    xor     r10d, r10d             # col 0..4
.dc_col:
    cmp     r10d, 5
    jae     .dc_next_row
    mov     r11d, 4
    sub     r11d, r10d
    bt      r9d, r11d
    jnc     .dc_skip_px
    lea     ecx, [esi + r10d]
    cmp     ecx, 0
    jl      .dc_skip_px
    cmp     ecx, r14d
    jge     .dc_skip_px
    push    rax
    imul    eax, r14d
    add     eax, ecx
    mov     [r13 + rax * 4], r8d
    pop     rax
.dc_skip_px:
    inc     r10d
    jmp     .dc_col
.dc_next_row:
    inc     ebx
    jmp     .dc_row
.dc_done:
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    ret

# ------------------------------------------------------------------------------
# ui_draw_text(state [rdi], x [esi], y [edx], str [rcx], color [r8d], max_chars [r9d])
# ------------------------------------------------------------------------------
ui_draw_text:
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15
    mov     r12, rcx               # str
    mov     r13d, esi              # cur x
    mov     r14d, edx              # y
    mov     r15d, r9d              # max_chars (0 = unlimited)
    xor     ebx, ebx               # count
.dt_loop:
    test    r15d, r15d
    jz      1f
    cmp     ebx, r15d
    jae     .dt_done
1:  movzx   ecx, byte ptr [r12 + rbx]
    test    ecx, ecx
    jz      .dt_done
    push    r8
    mov     esi, r13d
    mov     edx, r14d
    call    ui_draw_char
    pop     r8
    add     r13d, 6
    inc     ebx
    jmp     .dt_loop
.dt_done:
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    ret

# Helper: format uint32 [eax] to decimal NUL-terminated string in num_buf -> rax=ptr
fmt_u32:
    lea     r8, [rip + num_buf + 15]
    mov     byte ptr [r8], 0
    mov     ecx, 10
    test    eax, eax
    jnz     1f
    dec     r8
    mov     byte ptr [r8], '0'
    mov     rax, r8
    ret
1:  xor     edx, edx
    div     ecx
    add     dl, '0'
    dec     r8
    mov     [r8], dl
    test    eax, eax
    jnz     1b
    mov     rax, r8
    ret

# ------------------------------------------------------------------------------
# ui_draw_gb_scaled(state [rdi], gb_fb [rsi])
# Scales 160x144 shade indices (0..3) into ui_backbuf at UI_SCALE (1..4).
# ------------------------------------------------------------------------------
ui_draw_gb_scaled:
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15
    push    rbp
    mov     r12, rsi               # gb_fb (160*144 bytes)
    mov     eax, [rdi + UI_PALETTE]
    and     eax, 3
    shl     eax, 4
    lea     r13, [rip + ui_palettes]
    add     r13, rax               # 4 x uint32 palette entries
    mov     r14d, [rdi + UI_SCALE]
    mov     r15d, [rdi + UI_WIN_W] # stride = 160 * scale
    lea     rbp, [rip + ui_backbuf]

    xor     ebx, ebx               # src y = 0..143
.gs_y:
    cmp     ebx, DMG_SCREEN_H
    jae     .gs_done
    mov     eax, ebx
    imul    eax, r14d
    imul    eax, r15d
    lea     r8, [rbp + rax * 4]    # dst row 0 ptr
    xor     ecx, ecx               # src x = 0..159
.gs_x:
    cmp     ecx, DMG_SCREEN_W
    jae     .gs_dup_rows
    mov     eax, ebx
    imul    eax, DMG_SCREEN_W
    add     eax, ecx
    movzx   eax, byte ptr [r12 + rax]
    and     eax, 3
    mov     edx, [r13 + rax * 4]   # BGRA color
    mov     eax, ecx
    imul    eax, r14d
    lea     r9, [r8 + rax * 4]
    # Write scale pixels horizontally
    xor     r10d, r10d
.gs_sx:
    mov     [r9 + r10 * 4], edx
    inc     r10d
    cmp     r10d, r14d
    jb      .gs_sx
    inc     ecx
    jmp     .gs_x

.gs_dup_rows:
    # Duplicate the completed destination row (scale - 1) times vertically
    cmp     r14d, 1
    jbe     .gs_next_y
    mov     r10d, 1
.gs_sy:
    cmp     r10d, r14d
    jae     .gs_next_y
    mov     eax, r10d
    imul    eax, r15d
    push    rdi
    push    rsi
    lea     rdi, [r8 + rax * 4]
    mov     rsi, r8
    mov     ecx, r15d
    rep     movsd
    pop     rsi
    pop     rdi
    inc     r10d
    jmp     .gs_sy
.gs_next_y:
    inc     ebx
    jmp     .gs_y
.gs_done:
    pop     rbp
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    ret

# ------------------------------------------------------------------------------
# ui_draw_status_bar(state [rdi])
# Renders 24px bar below the scaled Game Boy screen.
# ------------------------------------------------------------------------------
ui_draw_status_bar:
    push    rbx
    push    r12
    mov     eax, [rdi + UI_SCALE]
    imul    eax, DMG_SCREEN_H
    mov     ebx, eax               # bar y
    mov     esi, 0
    mov     edx, ebx
    mov     ecx, [rdi + UI_WIN_W]
    mov     r8d, UI_STATUS_H
    mov     r9d, 0x001A1F24        # dark slate bar
    call    ui_draw_fill_rect
    # 1px top accent line
    mov     esi, 0
    mov     edx, ebx
    mov     ecx, [rdi + UI_WIN_W]
    mov     r8d, 1
    mov     r9d, 0x0048A878
    call    ui_draw_fill_rect

    lea     r12d, [ebx + 9]        # text y
    # ROM name (left)
    mov     esi, 8
    mov     edx, r12d
    lea     rcx, [rdi + UI_CUR_ROM_NAME]
    mov     r8d, 0x00E6F2EC
    mov     r9d, 24
    call    ui_draw_text

    # FPS (right area)
    mov     eax, [rdi + UI_FPS]
    call    fmt_u32
    mov     rcx, rax
    mov     esi, [rdi + UI_WIN_W]
    sub     esi, 132
    cmp     esi, 140
    jb      .sb_compact
    mov     edx, r12d
    mov     r8d, 0x009EE0B0
    xor     r9d, r9d
    call    ui_draw_text

    mov     esi, [rdi + UI_WIN_W]
    sub     esi, 114
    mov     edx, r12d
    lea     rcx, [rip + lbl_fps_pfx]
    mov     r8d, 0x009EE0B0
    xor     r9d, r9d
    call    ui_draw_text

    # Palette label
    mov     eax, [rdi + UI_PALETTE]
    and     eax, 3
    lea     rcx, [rip + ui_palette_names]
    mov     rcx, [rcx + rax * 8]
    mov     esi, [rdi + UI_WIN_W]
    sub     esi, 80
    mov     edx, r12d
    mov     r8d, 0x00D8C878
    xor     r9d, r9d
    call    ui_draw_text

    # Audio status
    lea     rcx, [rip + lbl_on]
    mov     r8d, 0x0078D8A8
    cmp     dword ptr [rdi + UI_MUTED], 0
    je      1f
    lea     rcx, [rip + lbl_muted]
    mov     r8d, 0x00E07070
1:  mov     esi, [rdi + UI_WIN_W]
    sub     esi, 40
    mov     edx, r12d
    xor     r9d, r9d
    call    ui_draw_text
.sb_compact:
    pop     r12
    pop     rbx
    ret

# ------------------------------------------------------------------------------
# ui_draw_browser(state [rdi])
# Renders the full-window ROM browser screen.
# ------------------------------------------------------------------------------
ui_draw_browser:
    push    rbx
    push    r12
    push    r13
    push    r14
    # Background fill
    xor     esi, esi
    xor     edx, edx
    mov     ecx, [rdi + UI_WIN_W]
    mov     r8d, [rdi + UI_WIN_H]
    mov     r9d, 0x00101618
    call    ui_draw_fill_rect
    # Header bar
    xor     esi, esi
    xor     edx, edx
    mov     ecx, [rdi + UI_WIN_W]
    mov     r8d, 28
    mov     r9d, 0x001F3A32
    call    ui_draw_fill_rect
    mov     esi, 12
    mov     edx, 10
    lea     rcx, [rip + lbl_browser_title]
    mov     r8d, 0x00E0F8D0
    xor     r9d, r9d
    call    ui_draw_text

    # Footer bar
    mov     edx, [rdi + UI_WIN_H]
    sub     edx, 22
    xor     esi, esi
    mov     ecx, [rdi + UI_WIN_W]
    mov     r8d, 22
    mov     r9d, 0x00182226
    call    ui_draw_fill_rect
    mov     esi, 12
    mov     edx, [rdi + UI_WIN_H]
    sub     edx, 14
    lea     rcx, [rip + lbl_browser_hint]
    mov     r8d, 0x0088C070
    xor     r9d, r9d
    call    ui_draw_text

    # Empty check
    mov     r12d, [rdi + UI_ROM_COUNT]
    test    r12d, r12d
    jnz     .br_list
    mov     esi, 24
    mov     edx, 60
    lea     rcx, [rip + lbl_no_roms]
    mov     r8d, 0x00E08880
    xor     r9d, r9d
    call    ui_draw_text
    jmp     .br_done

.br_list:
    # Visible rows = (win_h - 60) / 14
    mov     eax, [rdi + UI_WIN_H]
    sub     eax, 60
    xor     edx, edx
    mov     ecx, 14
    div     ecx
    mov     r13d, eax              # max visible rows
    mov     r14d, [rdi + UI_ROM_SCROLL]
    xor     ebx, ebx               # row idx
.br_row:
    cmp     ebx, r13d
    jae     .br_done
    lea     eax, [r14d + ebx]
    cmp     eax, r12d
    jae     .br_done
    push    rax
    mov     r10d, eax
    mov     edx, ebx
    imul    edx, 14
    add     edx, 36
    # Highlight selected row
    cmp     r10d, [rdi + UI_ROM_SEL]
    jne     .br_unsel
    push    rdx
    mov     esi, 8
    mov     ecx, [rdi + UI_WIN_W]
    sub     ecx, 16
    mov     r8d, 12
    mov     r9d, 0x002B5A44
    call    ui_draw_fill_rect
    pop     rdx
    push    rdx
    mov     esi, 12
    add     edx, 2
    lea     rcx, [rip + lbl_arrow]
    mov     r8d, 0x00E0F8D0
    xor     r9d, r9d
    call    ui_draw_text
    pop     rdx
    mov     r8d, 0x00FFFFFF
    jmp     .br_draw_name
.br_unsel:
    mov     r8d, 0x00B8CFC4
.br_draw_name:
    pop     rax
    push    rax
    mov     esi, 24
    add     edx, 2
    call    ui_romlist_get_name    # returns rax = name ptr
    mov     rcx, rax
    mov     r9d, [rdi + UI_WIN_W]
    sub     r9d, 36
    mov     eax, r9d
    push    rdx
    xor     edx, edx
    mov     r10d, 6
    div     r10d
    mov     r9d, eax               # max chars
    pop     rdx
    call    ui_draw_text
    pop     rax
    inc     ebx
    jmp     .br_row
.br_done:
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    ret

# ------------------------------------------------------------------------------
# ui_draw_pause_menu(state [rdi])
# Draws centered pause panel over current scaled Game Boy frame.
# ------------------------------------------------------------------------------
ui_draw_pause_menu:
    push    rbx
    push    r12
    push    r13
    push    r14
    mov     r12d, [rdi + UI_WIN_W]
    mov     r13d, [rdi + UI_WIN_H]
    mov     eax, r12d
    sub     eax, 210
    shr     eax, 1
    mov     ebx, eax               # panel x
    mov     eax, r13d
    sub     eax, 138
    shr     eax, 1
    mov     r14d, eax              # panel y

    # Outer border
    lea     esi, [ebx - 2]
    lea     edx, [r14d - 2]
    mov     ecx, 214
    mov     r8d, 142
    mov     r9d, 0x0088C070
    call    ui_draw_fill_rect
    # Panel body
    mov     esi, ebx
    mov     edx, r14d
    mov     ecx, 210
    mov     r8d, 138
    mov     r9d, 0x00142020
    call    ui_draw_fill_rect
    # Title bar
    mov     esi, ebx
    mov     edx, r14d
    mov     ecx, 210
    mov     r8d, 22
    mov     r9d, 0x0024463C
    call    ui_draw_fill_rect
    lea     esi, [ebx + 86]
    lea     edx, [r14d + 7]
    lea     rcx, [rip + lbl_pause_title]
    mov     r8d, 0x00E0F8D0
    xor     r9d, r9d
    call    ui_draw_text

    # 6 menu items
    xor     r10d, r10d
.pm_loop:
    cmp     r10d, UI_PAUSE_ITEMS
    jae     .pm_done
    push    r10
    mov     eax, r10d
    imul    eax, 17
    lea     edx, [r14d + 28 + eax]
    cmp     r10d, [rdi + UI_PAUSE_SEL]
    jne     .pm_unsel
    push    rdx
    lea     esi, [ebx + 8]
    sub     edx, 2
    mov     ecx, 194
    mov     r8d, 13
    mov     r9d, 0x002B5A44
    call    ui_draw_fill_rect
    pop     rdx
    push    rdx
    lea     esi, [ebx + 12]
    lea     rcx, [rip + lbl_arrow]
    mov     r8d, 0x00E0F8D0
    xor     r9d, r9d
    call    ui_draw_text
    pop     rdx
    mov     r8d, 0x00FFFFFF
    jmp     .pm_text
.pm_unsel:
    mov     r8d, 0x00B8CFC4
.pm_text:
    pop     r10
    push    r10
    lea     esi, [ebx + 24]
    cmp     r10d, 0
    jne     1f
    lea     rcx, [rip + lbl_p_resume]
    xor     r9d, r9d
    call    ui_draw_text
    jmp     .pm_next
1:  cmp     r10d, 1
    jne     2f
    lea     rcx, [rip + lbl_p_reset]
    xor     r9d, r9d
    call    ui_draw_text
    jmp     .pm_next
2:  cmp     r10d, 2
    jne     3f
    push    rdx
    push    r8
    lea     rcx, [rip + lbl_p_pal]
    xor     r9d, r9d
    call    ui_draw_text
    pop     r8
    pop     rdx
    mov     eax, [rdi + UI_PALETTE]
    and     eax, 3
    lea     rcx, [rip + ui_palette_names]
    mov     rcx, [rcx + rax * 8]
    lea     esi, [ebx + 80]
    xor     r9d, r9d
    call    ui_draw_text
    jmp     .pm_next
3:  cmp     r10d, 3
    jne     4f
    push    rdx
    push    r8
    lea     rcx, [rip + lbl_p_scale]
    xor     r9d, r9d
    call    ui_draw_text
    pop     r8
    pop     rdx
    push    rdx
    push    r8
    mov     eax, [rdi + UI_SCALE]
    call    fmt_u32
    mov     rcx, rax
    pop     r8
    pop     rdx
    lea     esi, [ebx + 68]
    push    rdx
    push    r8
    xor     r9d, r9d
    call    ui_draw_text
    pop     r8
    pop     rdx
    lea     esi, [ebx + 76]
    lea     rcx, [rip + lbl_x_char]
    xor     r9d, r9d
    call    ui_draw_text
    jmp     .pm_next
4:  cmp     r10d, 4
    jne     5f
    push    rdx
    push    r8
    lea     rcx, [rip + lbl_p_mute]
    xor     r9d, r9d
    call    ui_draw_text
    pop     r8
    pop     rdx
    lea     rcx, [rip + lbl_on]
    cmp     dword ptr [rdi + UI_MUTED], 0
    je      41f
    lea     rcx, [rip + lbl_muted]
41: lea     esi, [ebx + 68]
    xor     r9d, r9d
    call    ui_draw_text
    jmp     .pm_next
5:  lea     rcx, [rip + lbl_p_quit]
    xor     r9d, r9d
    call    ui_draw_text
.pm_next:
    pop     r10
    inc     r10d
    jmp     .pm_loop
.pm_done:
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    ret

# ------------------------------------------------------------------------------
# ui_dump_ppm(state [rdi], path [rsi]) -> eax=0 ok, -1 err
# Writes the full UI backbuffer (P6 RGB24 PPM) for headless visual verification.
# ------------------------------------------------------------------------------
ui_dump_ppm:
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15
    mov     r12, rdi
    # open(path, O_WRONLY|O_CREAT|O_TRUNC, 0644)
    mov     eax, SYS_OPEN
    mov     rdi, rsi
    mov     esi, O_WRONLY | O_CREAT | O_TRUNC
    mov     edx, FILE_MODE_644
    syscall
    cmp     rax, -4096
    ja      .ppm_err
    mov     r13d, eax              # fd

    # Build "P6\n<W> <H>\n255\n" in stack buffer
    sub     rsp, 64
    mov     byte ptr [rsp], 'P'
    mov     byte ptr [rsp+1], '6'
    mov     byte ptr [rsp+2], 10
    lea     r14, [rsp + 3]
    mov     eax, [r12 + UI_WIN_W]
    call    fmt_u32
    mov     rsi, rax
1:  mov     al, [rsi]
    test    al, al
    jz      2f
    mov     [r14], al
    inc     r14
    inc     rsi
    jmp     1b
2:  mov     byte ptr [r14], ' '
    inc     r14
    mov     eax, [r12 + UI_WIN_H]
    call    fmt_u32
    mov     rsi, rax
3:  mov     al, [rsi]
    test    al, al
    jz      4f
    mov     [r14], al
    inc     r14
    inc     rsi
    jmp     3b
4:  mov     dword ptr [r14], 0x3535320A   # "\n255"
    mov     word ptr [r14 + 4], 0x000A    # "\n"
    add     r14, 5
    mov     rdx, r14
    sub     rdx, rsp
    mov     eax, SYS_WRITE
    mov     edi, r13d
    mov     rsi, rsp
    syscall
    add     rsp, 64

    # Write RGB24 rows from BGRA backbuffer using a 2048-byte stack row buf
    mov     eax, [r12 + UI_WIN_W]
    imul    eax, [r12 + UI_WIN_H]
    mov     r14d, eax              # total pixels
    lea     r15, [rip + ui_backbuf]
    sub     rsp, 2048
    xor     ebx, ebx
.ppm_px:
    cmp     ebx, r14d
    jae     .ppm_close
    xor     ecx, ecx               # bytes in chunk
    mov     r8, rsp
.ppm_chunk:
    cmp     ebx, r14d
    jae     .ppm_flush
    cmp     ecx, 2043
    jae     .ppm_flush
    mov     eax, [r15 + rbx * 4]   # 0x00RRGGBB
    mov     edx, eax
    shr     edx, 16
    mov     [r8], dl               # R
    mov     edx, eax
    shr     edx, 8
    mov     [r8 + 1], dl           # G
    mov     [r8 + 2], al           # B
    add     r8, 3
    add     ecx, 3
    inc     ebx
    jmp     .ppm_chunk
.ppm_flush:
    mov     eax, SYS_WRITE
    mov     edi, r13d
    mov     rsi, rsp
    mov     edx, ecx
    syscall
    jmp     .ppm_px
.ppm_close:
    add     rsp, 2048
    mov     eax, SYS_CLOSE
    mov     edi, r13d
    syscall
    xor     eax, eax
    jmp     .ppm_ret
.ppm_err:
    mov     eax, -1
.ppm_ret:
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    ret
