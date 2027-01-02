.intel_syntax noprefix
.include "core/defs.inc"
.include "frontend/ui/ui_defs.inc"

# ==============================================================================
# MiloGB UI — ANSI 24-Bit Half-Block Terminal Renderer & Raw Termios Input
# Zero dependencies: pure Linux syscalls (TCGETS/TCSETS, READ/WRITE).
# ==============================================================================

.equ UI_ACT_QUIT,             0x0001
.equ UI_ACT_MENU,             0x0002
.equ UI_ACT_CONFIRM,          0x0004
.equ UI_ACT_UP,               0x0008
.equ UI_ACT_DOWN,             0x0010
.equ UI_ACT_LEFT,             0x0020
.equ UI_ACT_RIGHT,            0x0040
.equ UI_ACT_PALETTE,          0x0080
.equ UI_ACT_SCALE,            0x0100
.equ UI_ACT_MUTE,             0x0200
.equ UI_ACT_RESET,            0x0400

.equ TTY_COLS,                80
.equ TTY_ROWS,                24   # each row renders 2 vertical samples via '▀'

.section .rodata
tty_init_seq:   .ascii "\x1b[?25l\x1b[2J\x1b[H"
.equ tty_init_len, 13
tty_home_seq:   .ascii "\x1b[H"
.equ tty_home_len, 3
tty_exit_seq:   .ascii "\x1b[0m\x1b[?25h\n"
.equ tty_exit_len, 11
tty_fg_pfx:     .ascii "\x1b[38;2;"
tty_bg_pfx:     .ascii "\x1b[48;2;"
tty_half_blk:   .byte 0xE2, 0x96, 0x80   # UTF-8 '▀' (U+2580)
tty_eol_seq:    .ascii "\x1b[0m\n"

.bss
.align 8
tty_termios_tmp: .space 64
tty_out_buf:     .space 131072
tty_in_buf:      .space 64

.text
.global ui_tty_init
.global ui_tty_present
.global ui_tty_poll_events
.global ui_tty_close

# Append decimal uint8 [eax] to [rdi], returning updated rdi
append_u8:
    xor     edx, edx
    mov     ecx, 100
    div     ecx
    test    eax, eax
    jz      .u8_tens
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
    ret
.u8_tens:
    mov     eax, edx
    xor     edx, edx
    mov     ecx, 10
    div     ecx
    test    eax, eax
    jz      .u8_ones
    add     al, '0'
    mov     byte ptr [rdi], al
    inc     rdi
.u8_ones:
    add     dl, '0'
    mov     byte ptr [rdi], dl
    inc     rdi
    ret

# ------------------------------------------------------------------------------
# ui_tty_init(state [rdi]) -> eax (0=ok)
# ------------------------------------------------------------------------------
ui_tty_init:
    push    rbx
    mov     rbx, rdi
    mov     byte ptr [rbx + UI_TTY_ACTIVE], 0

    # Save current termios (may fail if stdin is piped, which is fine)
    mov     eax, SYS_IOCTL
    mov     edi, STDIN
    mov     esi, TCGETS
    lea     rdx, [rbx + UI_TTY_ORIG_TERMIOS]
    syscall
    test    rax, rax
    js      .tty_no_term

    # Copy to tmp and set raw non-blocking mode
    lea     rsi, [rbx + UI_TTY_ORIG_TERMIOS]
    lea     rdi, [rip + tty_termios_tmp]
    mov     ecx, 60
    rep     movsb

    lea     rdi, [rip + tty_termios_tmp]
    # c_lflag is at offset 12 in Linux x86-64 struct termios
    and     dword ptr [rdi + 12], ~(ICANON | ECHO | ISIG)
    # c_cc starts at offset 17
    mov     byte ptr [rdi + 17 + VMIN], 0
    mov     byte ptr [rdi + 17 + VTIME], 0

    mov     eax, SYS_IOCTL
    mov     edi, STDIN
    mov     esi, TCSETS
    lea     rdx, [rip + tty_termios_tmp]
    syscall
    test    rax, rax
    js      .tty_no_term
    mov     byte ptr [rbx + UI_TTY_ACTIVE], 1

    # Hide cursor & clear screen
    mov     eax, SYS_WRITE
    mov     edi, STDOUT
    lea     rsi, [rip + tty_init_seq]
    mov     edx, tty_init_len
    syscall

.tty_no_term:
    xor     eax, eax
    pop     rbx
    ret

# ------------------------------------------------------------------------------
# ui_tty_present(state [rdi]) — renders ui_backbuf via 80x24 ANSI half-blocks
# ------------------------------------------------------------------------------
ui_tty_present:
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15
    mov     r12, rdi
    mov     r13d, dword ptr [r12 + UI_WIN_W]
    mov     r14d, dword ptr [r12 + UI_WIN_H]
    test    r13d, r13d
    jz      .tp_done
    test    r14d, r14d
    jz      .tp_done

    lea     rdi, [rip + tty_out_buf]
    # Home cursor
    lea     rsi, [rip + tty_home_seq]
    mov     ecx, tty_home_len
    rep     movsb

    lea     r15, [rip + ui_backbuf]
    xor     r8d, r8d                # row (0..TTY_ROWS-1)
.tp_row:
    cmp     r8d, TTY_ROWS
    jge     .tp_flush

    # top_y = (row * 2) * win_h / (TTY_ROWS * 2) = row * win_h / TTY_ROWS
    mov     eax, r8d
    imul    eax, r14d
    xor     edx, edx
    mov     ecx, TTY_ROWS
    div     ecx
    mov     r9d, eax                # top_y

    # bot_y = (row * 2 + 1) * win_h / (TTY_ROWS * 2)
    mov     eax, r8d
    shl     eax, 1
    inc     eax
    imul    eax, r14d
    xor     edx, edx
    mov     ecx, (TTY_ROWS * 2)
    div     ecx
    cmp     eax, r14d
    jb      1f
    lea     eax, [r14d - 1]
1:  mov     r10d, eax               # bot_y

    xor     r11d, r11d              # col (0..TTY_COLS-1)
.tp_col:
    cmp     r11d, TTY_COLS
    jge     .tp_eol

    # src_x = col * win_w / TTY_COLS
    mov     eax, r11d
    imul    eax, r13d
    xor     edx, edx
    mov     ecx, TTY_COLS
    div     ecx
    mov     ebx, eax                # src_x

    # Top pixel (0x00RRGGBB)
    mov     eax, r9d
    imul    eax, r13d
    add     eax, ebx
    mov     esi, dword ptr [r15 + rax*4]
    push    rsi

    # Bot pixel
    mov     eax, r10d
    imul    eax, r13d
    add     eax, ebx
    mov     ebx, dword ptr [r15 + rax*4]
    pop     rsi                     # esi=top, ebx=bot

    # Emit "\x1b[38;2;R;G;Bm"
    mov     dword ptr [rdi + 0], 0x38335B1B  # "\x1b[38"
    mov     word ptr [rdi + 4], 0x323B       # ";2"
    mov     byte ptr [rdi + 6], ';'
    add     rdi, 7
    mov     eax, esi
    shr     eax, 16
    and     eax, 0xFF
    call    append_u8
    mov     byte ptr [rdi], ';'
    inc     rdi
    mov     eax, esi
    shr     eax, 8
    and     eax, 0xFF
    call    append_u8
    mov     byte ptr [rdi], ';'
    inc     rdi
    mov     eax, esi
    and     eax, 0xFF
    call    append_u8
    mov     byte ptr [rdi], 'm'
    inc     rdi

    # Emit "\x1b[48;2;R;G;Bm"
    mov     dword ptr [rdi + 0], 0x38345B1B  # "\x1b[48"
    mov     word ptr [rdi + 4], 0x323B       # ";2"
    mov     byte ptr [rdi + 6], ';'
    add     rdi, 7
    mov     eax, ebx
    shr     eax, 16
    and     eax, 0xFF
    call    append_u8
    mov     byte ptr [rdi], ';'
    inc     rdi
    mov     eax, ebx
    shr     eax, 8
    and     eax, 0xFF
    call    append_u8
    mov     byte ptr [rdi], ';'
    inc     rdi
    mov     eax, ebx
    and     eax, 0xFF
    call    append_u8
    mov     byte ptr [rdi], 'm'
    inc     rdi

    # Emit UTF-8 '▀'
    mov     byte ptr [rdi + 0], 0xE2
    mov     byte ptr [rdi + 1], 0x96
    mov     byte ptr [rdi + 2], 0x80
    add     rdi, 3

    inc     r11d
    jmp     .tp_col

.tp_eol:
    mov     dword ptr [rdi], 0x6D305B1B  # "\x1b[0m"
    mov     byte ptr [rdi + 4], '\n'
    add     rdi, 5
    inc     r8d
    jmp     .tp_row

.tp_flush:
    lea     rsi, [rip + tty_out_buf]
    sub     rdi, rsi
    mov     rdx, rdi
    mov     eax, SYS_WRITE
    mov     edi, STDOUT
    syscall

.tp_done:
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    ret

# ------------------------------------------------------------------------------
# ui_tty_poll_events(state [rdi]) -> eax = UI_ACT_* bitmask
# ------------------------------------------------------------------------------
ui_tty_poll_events:
    push    rbx
    push    r12
    push    r13
    mov     r12, rdi
    xor     r13d, r13d
    # Release momentary terminal keys each frame
    mov     byte ptr [r12 + UI_KBD_JOYPAD], 0xFF

    cmp     byte ptr [r12 + UI_TTY_ACTIVE], 0
    je      .te_done

    mov     eax, SYS_READ
    mov     edi, STDIN
    lea     rsi, [rip + tty_in_buf]
    mov     edx, 64
    syscall
    test    rax, rax
    jle     .te_done
    mov     rbx, rax
    lea     rsi, [rip + tty_in_buf]
    xor     ecx, ecx

.te_loop:
    cmp     rcx, rbx
    jge     .te_done
    movzx   eax, byte ptr [rsi + rcx]
    inc     rcx
    cmp     dword ptr [r12+UI_MODE],UI_MODE_PATH_ENTRY
    jne     .terminal_controls
    push    rcx
    push    rsi
    mov     rdi,r12
    mov     esi,eax
    call    ui_path_char
    or      r13d,eax
    pop     rsi
    pop     rcx
    jmp     .te_loop
.terminal_controls:
    cmp     eax, 0x1B               # ESC or arrow sequence
    jne     .te_char
    cmp     rcx, rbx
    jge     .te_menu
    movzx   edx, byte ptr [rsi + rcx]
    cmp     edx, '['
    jne     .te_esc_o
    inc     rcx
    cmp     rcx, rbx
    jge     .te_menu
    movzx   edx, byte ptr [rsi + rcx]
    inc     rcx
    cmp     edx, 'A'
    je      .te_up
    cmp     edx, 'B'
    je      .te_down
    cmp     edx, 'C'
    je      .te_right
    cmp     edx, 'D'
    je      .te_left
    jmp     .te_loop
.te_esc_o:
    cmp     edx, 'O'
    jne     .te_menu
    inc     rcx
    cmp     rcx, rbx
    jge     .te_menu
    movzx   edx, byte ptr [rsi + rcx]
    inc     rcx
    cmp     edx, 'P'                # F1
    je      .te_open
    jmp     .te_loop

.te_char:
    cmp     eax, 'A'
    jb      1f
    cmp     eax, 'Z'
    ja      1f
    add     eax, 32
1:  cmp     eax,'b'
    je      .te_rw
    cmp     eax,'t'
    je      .te_ff
    cmp     eax,'['
    je      .te_save
    cmp     eax,']'
    je      .te_load
    cmp     eax,'o'
    je      .te_open
    cmp     eax, 'q'
    je      .te_quit
    cmp     eax, 'p'
    je      .te_menu
    cmp     eax, 'c'
    je      .te_pal
    cmp     eax, 'm'
    je      .te_mute
    cmp     eax, 'r'
    je      .te_reset
    cmp     eax, '\n'
    je      .te_enter
    cmp     eax, '\r'
    je      .te_enter
    cmp     eax, 'z'
    je      .te_a
    cmp     eax, 'x'
    je      .te_b
    cmp     eax, 0x7F               # Backspace
    je      .te_sel
    cmp     eax, 'w'
    je      .te_up
    cmp     eax, 's'
    je      .te_down
    cmp     eax, 'a'
    je      .te_left
    cmp     eax, 'd'
    je      .te_right
    jmp     .te_loop

 .te_rw:
    xor byte ptr [r12+UI_KBD_HOT],HOT_REWIND
    jmp .te_loop
.te_ff:
    xor byte ptr [r12+UI_KBD_HOT],HOT_FAST
    jmp .te_loop
.te_save:
    or r13d,UI_ACT_SAVE
    jmp .te_loop
.te_load:
    or r13d,UI_ACT_LOAD
    jmp .te_loop
.te_open:
    or r13d,UI_ACT_OPEN_ROM
    jmp .te_loop
.te_up:
    or      r13d, UI_ACT_UP
    and     byte ptr [r12 + UI_KBD_JOYPAD], ~JOY_UP
    jmp     .te_loop
.te_down:
    or      r13d, UI_ACT_DOWN
    and     byte ptr [r12 + UI_KBD_JOYPAD], ~JOY_DOWN
    jmp     .te_loop
.te_left:
    or      r13d, UI_ACT_LEFT
    and     byte ptr [r12 + UI_KBD_JOYPAD], ~JOY_LEFT
    jmp     .te_loop
.te_right:
    or      r13d, UI_ACT_RIGHT
    and     byte ptr [r12 + UI_KBD_JOYPAD], ~JOY_RIGHT
    jmp     .te_loop
.te_a:
    and     byte ptr [r12 + UI_KBD_JOYPAD], ~JOY_A
    jmp     .te_loop
.te_b:
    and     byte ptr [r12 + UI_KBD_JOYPAD], ~JOY_B
    jmp     .te_loop
.te_sel:
    and     byte ptr [r12 + UI_KBD_JOYPAD], ~JOY_SELECT
    jmp     .te_loop
.te_enter:
    or      r13d, UI_ACT_CONFIRM
    and     byte ptr [r12 + UI_KBD_JOYPAD], ~JOY_START
    jmp     .te_loop
.te_menu:
    or      r13d, UI_ACT_MENU
    jmp     .te_loop
.te_pal:
    or      r13d, UI_ACT_PALETTE
    jmp     .te_loop
.te_mute:
    or      r13d, UI_ACT_MUTE
    jmp     .te_loop
.te_reset:
    or      r13d, UI_ACT_RESET
    jmp     .te_loop
.te_quit:
    or      r13d, UI_ACT_QUIT
    jmp     .te_loop

.te_done:
    mov     eax, r13d
    pop     r13
    pop     r12
    pop     rbx
    ret

# ------------------------------------------------------------------------------
# ui_tty_close(state [rdi])
# ------------------------------------------------------------------------------
ui_tty_close:
    push    rbx
    mov     rbx, rdi
    cmp     byte ptr [rbx + UI_TTY_ACTIVE], 0
    je      1f
    mov     eax, SYS_IOCTL
    mov     edi, STDIN
    mov     esi, TCSETS
    lea     rdx, [rbx + UI_TTY_ORIG_TERMIOS]
    syscall
    mov     byte ptr [rbx + UI_TTY_ACTIVE], 0
    mov     eax, SYS_WRITE
    mov     edi, STDOUT
    lea     rsi, [rip + tty_exit_seq]
    mov     edx, tty_exit_len
    syscall
1:  pop     rbx
    ret
