.intel_syntax noprefix
.include "core/defs.inc"
.include "frontend/ui/ui_defs.inc"

# ==============================================================================
# MiloGB Interactive Desktop UI Frontend (Styled after MiloSMS / CipherSMS)
# 100% Pure x86-64 GAS Assembly, Zero External Dependencies.
# Statically linked core via the public milogb_* C ABI.
# ==============================================================================

.section .rodata
msg_help:
    .ascii "MiloGB Desktop UI (x86-64 assembly, Linux)\n"
    .ascii "Usage: milogb-ui [options] [rom.gb | rom_dir]\n"
    .ascii "  --help, -h             Show this help message\n"
    .ascii "  --x11                  Force X11 AF_UNIX backend\n"
    .ascii "  --tty                  Force ANSI 24-bit terminal backend\n"
    .ascii "  --scale <1..4>         Integer pixel scale (default: 2)\n"
    .ascii "  --palette <0..3>       0=DMG, 1=Pocket, 2=Amber, 3=B&W\n"
    .ascii "  --theme <0|1>          0=Dark (default), 1=Light\n"
    .ascii "  --no-audio             Disable /dev/dsp OSS audio\n"
    .ascii "  --welcome              Start on welcome screen\n"
    .ascii "  --browser              Start in ROM browser modal\n"
    .ascii "  --input-cfg            Open input configuration screen\n"
    .ascii "  --start-pause          Open paused state\n"
    .ascii "  --open-menu <0..4>     Open top dropdown menu on startup\n"
    .ascii "  --open-sub <100|101>   Open Emulation submenu (100=Slot, 101=Speed)\n"
    .ascii "  --shortcuts            Show keyboard shortcuts modal\n"
    .ascii "  --about                Show about modal\n"
    .ascii "  --headless-frames <N>  Run N frames without sleeping, then exit\n"
    .ascii "  --dump-ui <out.ppm>    Dump final composed UI frame as P6 PPM\n"
.equ msg_help_len, (. - msg_help)

msg_err_rom:
    .ascii "milogb-ui: failed to load ROM\n"
.equ msg_err_rom_len, (. - msg_err_rom)

opt_help:      .asciz "--help"
opt_h:         .asciz "-h"
opt_x11:       .asciz "--x11"
opt_tty:       .asciz "--tty"
opt_scale:     .asciz "--scale"
opt_palette:   .asciz "--palette"
opt_theme:     .asciz "--theme"
opt_no_audio:  .asciz "--no-audio"
opt_welcome:   .asciz "--welcome"
opt_browser:   .asciz "--browser"
opt_input_cfg: .asciz "--input-cfg"
opt_pause:     .asciz "--start-pause"
opt_open_menu: .asciz "--open-menu"
opt_open_sub:  .asciz "--open-sub"
opt_shortcuts: .asciz "--shortcuts"
opt_about:     .asciz "--about"
opt_headless:  .asciz "--headless-frames"
opt_dump_ui:   .asciz "--dump-ui"
env_display:   .asciz "DISPLAY="
env_xauth:     .asciz "XAUTHORITY="
env_home:      .asciz "HOME="
default_dir:   .asciz "."

str_audio_pause: .asciz "Audio output stalled; paused (mute or resume)"
str_toast_win: .asciz "Mode: Windowed"
str_toast_fs:  .asciz "Mode: Fullscreen"

.bss
.align 16
ui_state:      .space UI_STATE_SIZE
ts_now:        .space 16

.text
.global _start

str_eq:
    xor     ecx, ecx
1:  movzx   eax, byte ptr [rdi + rcx]
    movzx   edx, byte ptr [rsi + rcx]
    cmp     eax, edx
    jne     .se_no
    test    eax, eax
    jz      .se_yes
    inc     ecx
    jmp     1b
.se_yes:
    mov     eax, 1
    ret
.se_no:
    xor     eax, eax
    ret

str_copy:
    xor     ecx, ecx
    dec     edx
1:  cmp     ecx, edx
    jge     2f
    mov     al, byte ptr [rsi + rcx]
    test    al, al
    jz      2f
    mov     byte ptr [rdi + rcx], al
    inc     ecx
    jmp     1b
2:  mov     byte ptr [rdi + rcx], 0
    ret

parse_u32:
    xor     eax, eax
    xor     ecx, ecx
1:  movzx   edx, byte ptr [rdi + rcx]
    cmp     edx, '0'
    jb      2f
    cmp     edx, '9'
    ja      2f
    imul    eax, eax, 10
    sub     edx, '0'
    add     eax, edx
    inc     ecx
    jmp     1b
2:  ret

check_is_dir:
    mov     eax, SYS_OPEN
    mov     esi, (O_RDONLY | O_DIRECTORY)
    xor     edx, edx
    syscall
    test    rax, rax
    js      .not_dir
    mov     rdi, rax
    mov     eax, SYS_CLOSE
    syscall
    mov     eax, 1
    ret
.not_dir:
    xor     eax, eax
    ret

update_win_dims:
    mov     eax, dword ptr [rdi + UI_SCALE]
    cmp     eax, 1
    jge     1f
    mov     eax, 1
1:  cmp     eax, UI_MAX_SCALE
    jle     2f
    mov     eax, UI_MAX_SCALE
2:  mov     dword ptr [rdi + UI_SCALE], eax
    mov     ecx, DMG_SCREEN_W
    imul    ecx, eax
    cmp     ecx, UI_BASE_W
    jge     3f
    mov     ecx, UI_BASE_W
3:  mov     dword ptr [rdi + UI_WIN_W], ecx
    mov     ecx, DMG_SCREEN_H
    imul    ecx, eax
    add     ecx, (UI_MENU_BAR_H + UI_STATUS_H)
    cmp     ecx, UI_BASE_H
    jge     4f
    mov     ecx, UI_BASE_H
4:  mov     dword ptr [rdi + UI_WIN_H], ecx
    ret

build_rom_path:
    push    rbx
    mov     rbx, rdi
    mov     r8, rsi
    lea     rdi, [rbx + UI_PATH_BUF]
    lea     rsi, [rbx + UI_DIR_PATH]
    xor     ecx, ecx
1:  mov     al, byte ptr [rsi + rcx]
    test    al, al
    jz      2f
    mov     byte ptr [rdi + rcx], al
    inc     ecx
    cmp     ecx, 480
    jl      1b
2:  test    ecx, ecx
    jz      3f
    cmp     byte ptr [rdi + rcx - 1], '/'
    je      3f
    mov     byte ptr [rdi + rcx], '/'
    inc     ecx
3:  xor     edx, edx
4:  mov     al, byte ptr [r8 + rdx]
    test    al, al
    jz      5f
    mov     byte ptr [rdi + rcx], al
    inc     ecx
    inc     edx
    cmp     ecx, 510
    jl      4b
5:  mov     byte ptr [rdi + rcx], 0
    pop     rbx
    ret

copy_basename:
    mov     r8, rsi
    mov     r9, rsi
1:  mov     al, byte ptr [r8]
    test    al, al
    jz      2f
    cmp     al, '/'
    jne     3f
    lea     r9, [r8 + 1]
3:  inc     r8
    jmp     1b
2:  mov     rsi, r9
    mov     edx, UI_ROM_NAME_LEN
    call    str_copy
    ret

# Set fullscreen mode (0=Windowed, 1=Fullscreen) — mutually exclusive!
set_fullscreen:
    and     edi, 1
    mov     byte ptr [r12 + UI_FULLSCREEN], dil
    cmp     dword ptr [r12 + UI_BACKEND], UI_BACKEND_X11
    jne     1f
    mov     esi, edi
    mov     rdi, r12
    call    ui_x11_set_fullscreen
1:  lea     rsi, [rip + str_toast_win]
    cmp     byte ptr [r12 + UI_FULLSCREEN], 0
    je      2f
    lea     rsi, [rip + str_toast_fs]
2:  mov     rdi, r12
    call    ui_toast
    ret

exec_cmd:
    push    rbx
    mov     ebx, eax

    # Cascading submenu parent headers keep the menu open
    cmp     ebx, CMD_SUB_SLOT
    je      .ec_open_sub
    cmp     ebx, CMD_SUB_SPEED
    je      .ec_open_sub

    mov     dword ptr [r12 + UI_OPEN_MENU], -1
    mov     dword ptr [r12 + UI_OPEN_SUB], -1
    mov     dword ptr [r12 + UI_HOVER_ITEM], -1
    mov     dword ptr [r12 + UI_HOVER_SUB], -1

    cmp     ebx, CMD_OPEN_ROM
    jne     1f
    mov     eax, dword ptr [r12 + UI_MODE]
    mov     dword ptr [r12 + UI_PREV_MODE], eax
    mov     dword ptr [r12 + UI_MODE], UI_MODE_BROWSER
    jmp     .ec_done
1:  cmp     ebx, CMD_INPUT_CFG
    jne     2f
    mov     eax, dword ptr [r12 + UI_MODE]
    mov     dword ptr [r12 + UI_PREV_MODE], eax
    mov     dword ptr [r12 + UI_MODE], UI_MODE_INPUT_CFG
    mov     byte ptr [r12 + UI_INPUT_WAIT], 0
    jmp     .ec_done
2:  cmp     ebx, CMD_QUIT
    jne     3f
    mov     dword ptr [r12 + UI_RUNNING], 0
    jmp     .ec_done
3:  cmp     ebx, CMD_MUTE
    jne     4f
    xor     dword ptr [r12 + UI_MUTED], 1
    mov     rdi, r12
    call    ui_audio_reset
    jmp     .ec_done
4:  cmp     ebx, CMD_PAUSE
    jne     5f
    cmp     byte ptr [r12 + UI_ROM_LOADED], 0
    je      .ec_done
    cmp     dword ptr [r12 + UI_MODE], UI_MODE_PAUSE
    jne     41f
    mov     dword ptr [r12 + UI_MODE], UI_MODE_PLAYING
    jmp     .ec_done
41: mov     dword ptr [r12 + UI_MODE], UI_MODE_PAUSE
    jmp     .ec_done
5:  cmp     ebx, CMD_RESET
    jne     6f
    cmp     byte ptr [r12 + UI_ROM_LOADED], 0
    je      .ec_done
    mov     rdi, qword ptr [r12 + UI_GB]
    call    milogb_reset
    mov     rdi, r12
    call    ui_audio_reset
    mov     dword ptr [r12 + UI_MODE], UI_MODE_PLAYING
    jmp     .ec_done
6:  cmp     ebx, CMD_SAVE_STATE
    jne     7f
    mov     rdi, r12
    call    ui_save_state
    jmp     .ec_done
7:  cmp     ebx, CMD_LOAD_STATE
    jne     8f
    mov     rdi, r12
    call    ui_load_state
    mov     rdi, r12
    call    ui_audio_reset
    jmp     .ec_done
8:  cmp     ebx, CMD_SLOT1
    jb      9f
    cmp     ebx, CMD_SLOT5
    ja      9f
    lea     eax, [ebx - CMD_SLOT1 + 1]
    mov     dword ptr [r12 + UI_SAVE_SLOT], eax
    mov     rdi, r12
    lea     rsi, [rip + str_toast_slot]
    call    ui_toast
    jmp     .ec_done
9:  cmp     ebx, CMD_SPD100
    jne     10f
    mov     dword ptr [r12 + UI_SPEED], 100
    mov     rdi, r12
    lea     rsi, [rip + str_toast_spd100]
    call    ui_toast
    jmp     .ec_done
10: cmp     ebx, CMD_SPD50
    jne     11f
    mov     dword ptr [r12 + UI_SPEED], 50
    mov     rdi, r12
    lea     rsi, [rip + str_toast_spd50]
    call    ui_toast
    jmp     .ec_done
11: cmp     ebx, CMD_SPD25
    jne     12f
    mov     dword ptr [r12 + UI_SPEED], 25
    mov     rdi, r12
    lea     rsi, [rip + str_toast_spd25]
    call    ui_toast
    jmp     .ec_done
12: cmp     ebx, CMD_STATUS_BAR
    jne     13f
    xor     byte ptr [r12 + UI_SHOW_STATUS], 1
    jmp     .ec_done
13: cmp     ebx, CMD_THEME_DARK
    jne     14f
    mov     byte ptr [r12 + UI_THEME], 0
    mov     rdi, r12
    lea     rsi, [rip + str_toast_theme_d]
    call    ui_toast
    jmp     .ec_done
14: cmp     ebx, CMD_THEME_LIGHT
    jne     15f
    mov     byte ptr [r12 + UI_THEME], 1
    mov     rdi, r12
    lea     rsi, [rip + str_toast_theme_l]
    call    ui_toast
    jmp     .ec_done
15: cmp     ebx, CMD_WINDOWED
    jne     16f
    xor     edi, edi
    call    set_fullscreen
    jmp     .ec_done
16: cmp     ebx, CMD_FULLSCREEN
    jne     17f
    mov     edi, 1
    call    set_fullscreen
    jmp     .ec_done
17: cmp     ebx, CMD_SCREENSHOT
    jne     18f
    mov     rdi, r12
    call    ui_take_screenshot
    jmp     .ec_done
18: cmp     ebx, CMD_SHORTCUTS
    jne     21f
    mov     eax, dword ptr [r12 + UI_MODE]
    mov     dword ptr [r12 + UI_PREV_MODE], eax
    mov     dword ptr [r12 + UI_MODE], UI_MODE_SHORTCUTS
    jmp     .ec_done
21: cmp     ebx, CMD_ABOUT
    jne     .ec_done
    mov     eax, dword ptr [r12 + UI_MODE]
    mov     dword ptr [r12 + UI_PREV_MODE], eax
    mov     dword ptr [r12 + UI_MODE], UI_MODE_ABOUT
    jmp     .ec_done

.ec_open_sub:
    mov     dword ptr [r12 + UI_OPEN_SUB], ebx
.ec_done:
    pop     rbx
    ret

# ------------------------------------------------------------------------------
# Entry point: _start
# ------------------------------------------------------------------------------
_start:
    mov     r15, rsp
    and     rsp, -16
    lea     r12, [rip + ui_state]

    # Defaults (Windowed ON by default!)
    mov     dword ptr [r12 + UI_BACKEND], UI_BACKEND_AUTO
    mov     dword ptr [r12 + UI_MODE], UI_MODE_WELCOME
    mov     dword ptr [r12 + UI_PREV_MODE], UI_MODE_WELCOME
    mov     dword ptr [r12 + UI_SCALE], 2
    mov     dword ptr [r12 + UI_PALETTE], 0
    mov     dword ptr [r12 + UI_MUTED], 0
    mov     dword ptr [r12 + UI_RUNNING], 1
    mov     byte  ptr [r12 + UI_JOYPAD], 0xFF
    mov     byte  ptr [r12 + UI_KBD_JOYPAD], 0xFF
    mov     byte  ptr [r12 + UI_PAD_JOYPAD], 0xFF
    mov     dword ptr [r12 + UI_AUDIO_FD], -1
    mov     dword ptr [r12 + UI_X11_FD], -1
    mov     dword ptr [r12 + UI_PAD_FD], -1
    mov     dword ptr [r12 + UI_FPS], 60
    mov     byte  ptr [r12 + UI_THEME], 0
    mov     byte  ptr [r12 + UI_SHOW_STATUS], 1
    mov     byte  ptr [r12 + UI_FULLSCREEN], 0
    mov     dword ptr [r12 + UI_SAVE_SLOT], 1
    mov     dword ptr [r12 + UI_SPEED], 100
    mov     dword ptr [r12 + UI_OPEN_MENU], -1
    mov     dword ptr [r12 + UI_OPEN_SUB], -1
    mov     dword ptr [r12 + UI_HOVER_MENU], -1
    mov     dword ptr [r12 + UI_HOVER_ITEM], -1
    mov     dword ptr [r12 + UI_HOVER_SUB], -1
    mov     dword ptr [r12 + UI_SHOT_COUNTER], 1

    mov     r13, qword ptr [r15]
    lea     r14, [r15 + 8]
    lea     rbx, [r14 + r13*8 + 8]

.env_loop:
    mov     rsi, qword ptr [rbx]
    test    rsi, rsi
    jz      .env_done
    add     rbx, 8
    lea     rdi, [rip + env_display]
    xor     ecx, ecx
1:  cmp     ecx, 8
    je      .found_disp
    mov     al, byte ptr [rsi + rcx]
    cmp     al, byte ptr [rdi + rcx]
    jne     .chk_xauth
    inc     ecx
    jmp     1b
.chk_xauth:
    lea     rdi, [rip + env_xauth]
    xor     ecx, ecx
1:  cmp     ecx, 11
    je      .found_xauth
    mov     al, byte ptr [rsi + rcx]
    cmp     al, byte ptr [rdi + rcx]
    jne     .chk_home
    inc     ecx
    jmp     1b
.found_xauth:
    add     rsi, 11
    lea     rdi, [r12 + UI_XAUTH_PATH]
    mov     edx, 256
    call    str_copy
    jmp     .env_loop
.chk_home:
    lea     rdi, [rip + env_home]
    xor     ecx, ecx
1:  cmp     ecx, 5
    je      .found_home
    mov     al, byte ptr [rsi + rcx]
    cmp     al, byte ptr [rdi + rcx]
    jne     .env_loop
    inc     ecx
    jmp     1b
.found_home:
    add     rsi, 5
    lea     rdi, [r12 + UI_HOME_ENV]
    mov     edx, 128
    call    str_copy
    jmp     .env_loop
.found_disp:
    add     rsi, 8
    lea     rdi, [r12 + UI_DISPLAY_ENV]
    mov     edx, 64
    call    str_copy
    jmp     .env_loop
.env_done:

    # Initialize $HOME/.local/share/HodgkinsStudios/MiloGB/ & load input.cfg
    mov     rdi, r12
    call    ui_data_init
    mov     rdi, r12
    call    ui_input_init

    # Parse CLI arguments
    mov     ebx, 1
    xor     r15d, r15d
    xor     ebp, ebp

.arg_loop:
    cmp     ebx, r13d
    jge     .args_done
    mov     rdi, qword ptr [r14 + rbx*8]
    inc     ebx

    lea     rsi, [rip + opt_help]
    call    str_eq
    test    eax, eax
    jnz     .do_help
    lea     rsi, [rip + opt_h]
    call    str_eq
    test    eax, eax
    jnz     .do_help

    lea     rsi, [rip + opt_x11]
    call    str_eq
    test    eax, eax
    jz      1f
    mov     dword ptr [r12 + UI_BACKEND], UI_BACKEND_X11
    jmp     .arg_loop
1:  lea     rsi, [rip + opt_tty]
    call    str_eq
    test    eax, eax
    jz      2f
    mov     dword ptr [r12 + UI_BACKEND], UI_BACKEND_TTY
    jmp     .arg_loop
2:  lea     rsi, [rip + opt_no_audio]
    call    str_eq
    test    eax, eax
    jz      3f
    mov     byte ptr [r12 + UI_NO_AUDIO], 1
    jmp     .arg_loop
3:  lea     rsi, [rip + opt_browser]
    call    str_eq
    test    eax, eax
    jz      4f
    or      ebp, 1
    jmp     .arg_loop
4:  lea     rsi, [rip + opt_pause]
    call    str_eq
    test    eax, eax
    jz      5f
    or      ebp, 2
    jmp     .arg_loop
5:  lea     rsi, [rip + opt_welcome]
    call    str_eq
    test    eax, eax
    jz      6f
    or      ebp, 4
    jmp     .arg_loop
6:  lea     rsi, [rip + opt_shortcuts]
    call    str_eq
    test    eax, eax
    jz      7f
    or      ebp, 8
    jmp     .arg_loop
7:  lea     rsi, [rip + opt_about]
    call    str_eq
    test    eax, eax
    jz      8f
    or      ebp, 16
    jmp     .arg_loop
8:  lea     rsi, [rip + opt_input_cfg]
    call    str_eq
    test    eax, eax
    jz      9f
    or      ebp, 32
    jmp     .arg_loop
9:  lea     rsi, [rip + opt_scale]
    call    str_eq
    test    eax, eax
    jz      10f
    cmp     ebx, r13d
    jge     .arg_loop
    mov     rdi, qword ptr [r14 + rbx*8]
    inc     ebx
    call    parse_u32
    mov     dword ptr [r12 + UI_SCALE], eax
    jmp     .arg_loop
10: lea     rsi, [rip + opt_palette]
    call    str_eq
    test    eax, eax
    jz      11f
    cmp     ebx, r13d
    jge     .arg_loop
    mov     rdi, qword ptr [r14 + rbx*8]
    inc     ebx
    call    parse_u32
    and     eax, 3
    mov     dword ptr [r12 + UI_PALETTE], eax
    jmp     .arg_loop
11: lea     rsi, [rip + opt_theme]
    call    str_eq
    test    eax, eax
    jz      12f
    cmp     ebx, r13d
    jge     .arg_loop
    mov     rdi, qword ptr [r14 + rbx*8]
    inc     ebx
    call    parse_u32
    and     eax, 1
    mov     byte ptr [r12 + UI_THEME], al
    jmp     .arg_loop
12: lea     rsi, [rip + opt_open_menu]
    call    str_eq
    test    eax, eax
    jz      13f
    cmp     ebx, r13d
    jge     .arg_loop
    mov     rdi, qword ptr [r14 + rbx*8]
    inc     ebx
    call    parse_u32
    cmp     eax, 4
    ja      .arg_loop
    mov     dword ptr [r12 + UI_OPEN_MENU], eax
    jmp     .arg_loop
13: lea     rsi, [rip + opt_open_sub]
    call    str_eq
    test    eax, eax
    jz      14f
    cmp     ebx, r13d
    jge     .arg_loop
    mov     rdi, qword ptr [r14 + rbx*8]
    inc     ebx
    call    parse_u32
    mov     dword ptr [r12 + UI_OPEN_SUB], eax
    jmp     .arg_loop
14: lea     rsi, [rip + opt_headless]
    call    str_eq
    test    eax, eax
    jz      15f
    cmp     ebx, r13d
    jge     .arg_loop
    mov     rdi, qword ptr [r14 + rbx*8]
    inc     ebx
    call    parse_u32
    mov     dword ptr [r12 + UI_HEADLESS_LIMIT], eax
    jmp     .arg_loop
15: lea     rsi, [rip + opt_dump_ui]
    call    str_eq
    test    eax, eax
    jz      16f
    cmp     ebx, r13d
    jge     .arg_loop
    mov     rsi, qword ptr [r14 + rbx*8]
    inc     ebx
    lea     rdi, [r12 + UI_DUMP_UI_PATH]
    mov     edx, 256
    call    str_copy
    jmp     .arg_loop
16: mov     r15, rdi
    jmp     .arg_loop

.do_help:
    mov     eax, SYS_WRITE
    mov     edi, STDOUT
    lea     rsi, [rip + msg_help]
    mov     edx, msg_help_len
    syscall
    xor     edi, edi
    mov     eax, SYS_EXIT
    syscall

.args_done:
    mov     rdi, r12
    call    update_win_dims
    call    milogb_create
    test    rax, rax
    jz      .exit_err
    mov     qword ptr [r12 + UI_GB], rax

    test    r15, r15
    jnz     .have_pos
    mov     rdi, r12
    lea     rsi, [rip + default_dir]
    call    ui_romlist_scan
    mov     dword ptr [r12 + UI_MODE], UI_MODE_WELCOME
    jmp     .apply_mode_flags

.have_pos:
    mov     rdi, r15
    call    check_is_dir
    test    eax, eax
    jz      .pos_is_file
    mov     rdi, r12
    mov     rsi, r15
    call    ui_romlist_scan
    mov     dword ptr [r12 + UI_MODE], UI_MODE_BROWSER
    jmp     .apply_mode_flags

.pos_is_file:
    mov     rdi, r12
    mov     rsi, r15
    call    ui_load_rom_file
    test    eax, eax
    jnz     .rom_err
    mov     byte ptr [r12 + UI_ROM_LOADED], 1
    lea     rdi, [r12 + UI_CUR_ROM_NAME]
    mov     rsi, r15
    call    copy_basename
    mov     rdi, r12
    lea     rsi, [rip + default_dir]
    call    ui_romlist_scan
    mov     dword ptr [r12 + UI_MODE], UI_MODE_PLAYING

.apply_mode_flags:
    test    ebp, 1
    jz      1f
    mov     dword ptr [r12 + UI_MODE], UI_MODE_BROWSER
1:  test    ebp, 2
    jz      2f
    mov     dword ptr [r12 + UI_MODE], UI_MODE_PAUSE
2:  test    ebp, 4
    jz      3f
    mov     dword ptr [r12 + UI_MODE], UI_MODE_WELCOME
3:  test    ebp, 8
    jz      4f
    mov     dword ptr [r12 + UI_MODE], UI_MODE_SHORTCUTS
4:  test    ebp, 16
    jz      5f
    mov     dword ptr [r12 + UI_MODE], UI_MODE_ABOUT
5:  test    ebp, 32
    jz      .init_backends
    mov     dword ptr [r12 + UI_MODE], UI_MODE_INPUT_CFG
    jmp     .init_backends

.rom_err:
    mov     eax, SYS_WRITE
    mov     edi, STDERR
    lea     rsi, [rip + msg_err_rom]
    mov     edx, msg_err_rom_len
    syscall
    jmp     .exit_err

.init_backends:
    mov     eax, dword ptr [r12 + UI_HEADLESS_LIMIT]
    test    eax, eax
    jz      .pick_backend
    cmp     dword ptr [r12 + UI_BACKEND], UI_BACKEND_TTY
    je      .do_tty_init
    cmp     dword ptr [r12 + UI_BACKEND], UI_BACKEND_X11
    je      .do_x11_init
    cmp     byte ptr [r12 + UI_DUMP_UI_PATH], 0
    jne     .backend_ready

.pick_backend:
    cmp     dword ptr [r12 + UI_BACKEND], UI_BACKEND_TTY
    je      .do_tty_init
    cmp     dword ptr [r12 + UI_BACKEND], UI_BACKEND_X11
    je      .do_x11_init
    mov     rdi, r12
    call    ui_x11_init
    test    eax, eax
    jz      .x11_ok
.do_tty_init:
    mov     dword ptr [r12 + UI_BACKEND], UI_BACKEND_TTY
    mov     rdi, r12
    call    ui_tty_init
    jmp     .backend_ready
.do_x11_init:
    mov     rdi, r12
    call    ui_x11_init
    test    eax, eax
    jnz     .exit_err
.x11_ok:
    mov     dword ptr [r12 + UI_BACKEND], UI_BACKEND_X11

.backend_ready:
    mov     rdi, r12
    call    ui_audio_init

    mov     eax, SYS_CLOCK_GETTIME
    mov     edi, CLOCK_MONOTONIC
    lea     rsi, [r12 + UI_NEXT_FRAME_SEC]
    syscall
    mov     rax, qword ptr [r12 + UI_NEXT_FRAME_SEC]
    imul    rax, 1000000000
    add     rax, qword ptr [r12 + UI_NEXT_FRAME_NSEC]
    mov     qword ptr [r12 + UI_FPS_START_NS], rax

# ------------------------------------------------------------------------------
# Main Loop
# ------------------------------------------------------------------------------
.main_loop:
    mov     rdi, r12
    call    ui_audio_flush
    cmp     dword ptr [r12 + UI_RUNNING], 0
    je      .cleanup

    mov     byte ptr [r12 + UI_MOUSE_CLICK], 0
    xor     r13d, r13d
    cmp     dword ptr [r12 + UI_BACKEND], UI_BACKEND_X11
    jne     1f
    mov     rdi, r12
    call    ui_x11_poll_events
    mov     r13d, eax
    jmp     2f
1:  cmp     dword ptr [r12 + UI_BACKEND], UI_BACKEND_TTY
    jne     2f
    mov     rdi, r12
    call    ui_tty_poll_events
    mov     r13d, eax
2:
    # Poll Linux gamepad (/dev/input/js0..3) and combine active-low joypad masks
    mov     rdi, r12
    call    ui_pad_poll
    movzx   eax, byte ptr [r12 + UI_KBD_JOYPAD]
    and     al, byte ptr [r12 + UI_PAD_JOYPAD]
    mov     byte ptr [r12 + UI_JOYPAD], al

    # Update hover states (menu bar, dropdown, cascading submenu)
    mov     edi, dword ptr [r12 + UI_MOUSE_X]
    mov     esi, dword ptr [r12 + UI_MOUSE_Y]
    call    ui_hit_menu_bar
    mov     dword ptr [r12 + UI_HOVER_MENU], eax
    cmp     dword ptr [r12 + UI_OPEN_MENU], 0
    jl      .chk_global
    mov     rdi, r12
    mov     esi, dword ptr [r12 + UI_MOUSE_X]
    mov     edx, dword ptr [r12 + UI_MOUSE_Y]
    call    ui_hit_dropdown
    cmp     eax, CMD_SUB_SLOT
    je      .hov_sub
    cmp     eax, CMD_SUB_SPEED
    je      .hov_sub
    jmp     .chk_sub_hov
.hov_sub:
    mov     dword ptr [r12 + UI_OPEN_SUB], eax
.chk_sub_hov:
    mov     rdi, r12
    mov     esi, dword ptr [r12 + UI_MOUSE_X]
    mov     edx, dword ptr [r12 + UI_MOUSE_Y]
    call    ui_hit_submenu

.chk_global:
    test    r13d, UI_ACT_QUIT
    jz      1f
    mov     dword ptr [r12 + UI_RUNNING], 0
    jmp     .cleanup
1:  test    r13d, UI_ACT_OPEN_ROM
    jz      2f
    mov     eax, CMD_OPEN_ROM
    call    exec_cmd
2:  test    r13d, UI_ACT_PAUSE
    jz      3f
    mov     eax, CMD_PAUSE
    call    exec_cmd
3:  test    r13d, UI_ACT_SAVE
    jz      4f
    mov     eax, CMD_SAVE_STATE
    call    exec_cmd
4:  test    r13d, UI_ACT_LOAD
    jz      5f
    mov     eax, CMD_LOAD_STATE
    call    exec_cmd
5:  test    r13d, UI_ACT_SHOT
    jz      6f
    mov     eax, CMD_SCREENSHOT
    call    exec_cmd
6:  test    r13d, UI_ACT_MENU_TOGGLE
    jz      7f
    cmp     dword ptr [r12 + UI_OPEN_MENU], 0
    jl      61f
    mov     dword ptr [r12 + UI_OPEN_MENU], -1
    mov     dword ptr [r12 + UI_OPEN_SUB], -1
    jmp     7f
61: mov     dword ptr [r12 + UI_OPEN_MENU], 0
7:  test    r13d, UI_ACT_MUTE
    jz      8f
    xor     dword ptr [r12 + UI_MUTED], 1
    mov     rdi, r12
    call    ui_audio_reset
8:  test    r13d, UI_ACT_RESET
    jz      9f
    mov     eax, CMD_RESET
    call    exec_cmd
9:
    # Handle mouse clicks on top menu bar, cascading submenu, or dropdown first
    cmp     byte ptr [r12 + UI_MOUSE_CLICK], 0
    je      .dispatch_mode
    mov     edi, dword ptr [r12 + UI_MOUSE_X]
    mov     esi, dword ptr [r12 + UI_MOUSE_Y]
    call    ui_hit_menu_bar
    cmp     eax, 0
    jl      .click_not_bar
    mov     dword ptr [r12 + UI_OPEN_SUB], -1
    cmp     eax, dword ptr [r12 + UI_OPEN_MENU]
    jne     .open_m
    mov     dword ptr [r12 + UI_OPEN_MENU], -1
    jmp     .consume_click
.open_m:
    mov     dword ptr [r12 + UI_OPEN_MENU], eax
    jmp     .consume_click

.click_not_bar:
    cmp     dword ptr [r12 + UI_OPEN_MENU], 0
    jl      .dispatch_mode
    # Check cascading submenu first
    mov     rdi, r12
    mov     esi, dword ptr [r12 + UI_MOUSE_X]
    mov     edx, dword ptr [r12 + UI_MOUSE_Y]
    call    ui_hit_submenu
    test    eax, eax
    jz      .click_dd
    call    exec_cmd
    jmp     .consume_click
.click_dd:
    mov     rdi, r12
    mov     esi, dword ptr [r12 + UI_MOUSE_X]
    mov     edx, dword ptr [r12 + UI_MOUSE_Y]
    call    ui_hit_dropdown
    test    eax, eax
    jz      .close_dd
    call    exec_cmd
    jmp     .consume_click
.close_dd:
    mov     dword ptr [r12 + UI_OPEN_MENU], -1
    mov     dword ptr [r12 + UI_OPEN_SUB], -1
.consume_click:
    mov     byte ptr [r12 + UI_MOUSE_CLICK], 0

.dispatch_mode:
    mov     eax, dword ptr [r12 + UI_MODE]
    cmp     eax, UI_MODE_WELCOME
    je      .mode_welcome
    cmp     eax, UI_MODE_BROWSER
    je      .mode_browser
    cmp     eax, UI_MODE_INPUT_CFG
    je      .mode_input_cfg
    cmp     eax, UI_MODE_SHORTCUTS
    je      .mode_modal_info
    cmp     eax, UI_MODE_ABOUT
    je      .mode_modal_info
    cmp     eax, UI_MODE_PAUSE
    je      .mode_pause
    jmp     .mode_playing

# --- WELCOME MODE ---
.mode_welcome:
    test    r13d, UI_ACT_MENU
    jz      1f
    cmp     dword ptr [r12 + UI_OPEN_MENU], 0
    jl      11f
    mov     dword ptr [r12 + UI_OPEN_MENU], -1
    mov     dword ptr [r12 + UI_OPEN_SUB], -1
    jmp     1f
11: movzx   edi, byte ptr [r12 + UI_FULLSCREEN]
    xor     edi, 1
    call    set_fullscreen
1:  cmp     byte ptr [r12 + UI_MOUSE_CLICK], 0
    je      2f
    mov     edi, dword ptr [r12 + UI_MOUSE_X]
    mov     esi, dword ptr [r12 + UI_MOUSE_Y]
    call    ui_hit_welcome_btn
    test    eax, eax
    jz      2f
    mov     eax, CMD_OPEN_ROM
    call    exec_cmd
2:  mov     rdi, r12
    call    ui_draw_welcome
    jmp     .draw_chrome

# --- INPUT CONFIG MODE ---
.mode_input_cfg:
    test    r13d, UI_ACT_MENU
    jz      1f
    mov     byte ptr [r12 + UI_INPUT_WAIT], 0
    mov     eax, dword ptr [r12 + UI_PREV_MODE]
    mov     dword ptr [r12 + UI_MODE], eax
    jmp     .dispatch_mode
1:  test    r13d, UI_ACT_ANY_KEY
    jz      2f
    mov     rdi, r12
    mov     esi, dword ptr [r12 + UI_LAST_KEYCODE]
    call    ui_handle_input_cfg_key
2:  cmp     byte ptr [r12 + UI_MOUSE_CLICK], 0
    je      3f
    mov     rdi, r12
    mov     esi, dword ptr [r12 + UI_MOUSE_X]
    mov     edx, dword ptr [r12 + UI_MOUSE_Y]
    call    ui_handle_input_cfg_click
    test    eax, eax
    jnz     3f
    mov     eax, dword ptr [r12 + UI_PREV_MODE]
    mov     dword ptr [r12 + UI_MODE], eax
    jmp     .dispatch_mode
3:  mov     rdi, r12
    call    ui_draw_input_cfg
    jmp     .draw_chrome

# --- MODAL INFO (Shortcuts / About) ---
.mode_modal_info:
    test    r13d, UI_ACT_MENU
    jnz     .close_modal
    cmp     byte ptr [r12 + UI_MOUSE_CLICK], 0
    jne     .close_modal
    jmp     .render_modal_info
.close_modal:
    mov     eax, dword ptr [r12 + UI_PREV_MODE]
    mov     dword ptr [r12 + UI_MODE], eax
    jmp     .dispatch_mode
.render_modal_info:
    cmp     byte ptr [r12 + UI_ROM_LOADED], 0
    je      1f
    mov     rdi, qword ptr [r12 + UI_GB]
    call    milogb_get_framebuffer
    mov     rdi, r12
    mov     rsi, rax
    call    ui_draw_gb_viewport
    jmp     2f
1:  mov     rdi, r12
    call    ui_draw_welcome
2:  cmp     dword ptr [r12 + UI_MODE], UI_MODE_SHORTCUTS
    jne     3f
    mov     rdi, r12
    call    ui_draw_shortcuts_modal
    jmp     .draw_chrome
3:  mov     rdi, r12
    call    ui_draw_about_modal
    jmp     .draw_chrome

# --- BROWSER MODE ---
.mode_browser:
    test    r13d, UI_ACT_MENU
    jz      1f
    mov     eax, dword ptr [r12 + UI_PREV_MODE]
    mov     dword ptr [r12 + UI_MODE], eax
    jmp     .dispatch_mode
1:  test    r13d, UI_ACT_UP
    jz      2f
    mov     eax, dword ptr [r12 + UI_ROM_SEL]
    test    eax, eax
    jz      2f
    dec     eax
    mov     dword ptr [r12 + UI_ROM_SEL], eax
    cmp     eax, dword ptr [r12 + UI_ROM_SCROLL]
    jge     2f
    mov     dword ptr [r12 + UI_ROM_SCROLL], eax
2:  test    r13d, UI_ACT_DOWN
    jz      3f
    mov     eax, dword ptr [r12 + UI_ROM_SEL]
    mov     ecx, dword ptr [r12 + UI_ROM_COUNT]
    dec     ecx
    cmp     eax, ecx
    jge     3f
    inc     eax
    mov     dword ptr [r12 + UI_ROM_SEL], eax
    mov     edx, dword ptr [r12 + UI_ROM_SCROLL]
    add     edx, 15
    cmp     eax, edx
    jl      3f
    inc     dword ptr [r12 + UI_ROM_SCROLL]
3:  cmp     byte ptr [r12 + UI_MOUSE_CLICK], 0
    je      4f
    mov     rdi, r12
    mov     esi, dword ptr [r12 + UI_MOUSE_X]
    mov     edx, dword ptr [r12 + UI_MOUSE_Y]
    call    ui_hit_browser_row
    cmp     eax, 0
    jl      4f
    mov     dword ptr [r12 + UI_ROM_SEL], eax
    or      r13d, UI_ACT_CONFIRM
4:  test    r13d, UI_ACT_CONFIRM
    jz      .render_browser
    cmp     dword ptr [r12 + UI_ROM_COUNT], 0
    je      .render_browser
    mov     eax, dword ptr [r12 + UI_ROM_SEL]
    call    ui_romlist_get_name
    test    rax, rax
    jz      .render_browser
    push    rax
    mov     rdi, r12
    mov     rsi, rax
    call    build_rom_path
    mov     rdi, r12
    lea     rsi, [r12 + UI_PATH_BUF]
    call    ui_load_rom_file
    pop     rsi
    test    eax, eax
    jnz     .rom_load_fail
    mov     byte ptr [r12 + UI_ROM_LOADED], 1
    lea     rdi, [r12 + UI_CUR_ROM_NAME]
    mov     edx, UI_ROM_NAME_LEN
    call    str_copy
    mov     dword ptr [r12 + UI_MODE], UI_MODE_PLAYING
    mov     rdi, r12
    lea     rsi, [rip + str_toast_rom_ok]
    call    ui_toast
    jmp     .render_browser
.rom_load_fail:
    mov     rdi, r12
    lea     rsi, [rip + str_toast_rom_fail]
    call    ui_toast
.render_browser:
    mov     rdi, r12
    call    ui_draw_desktop_browser
    jmp     .draw_chrome

# --- PLAYING MODE ---
.mode_playing:
    test    r13d, UI_ACT_MENU
    jz      1f
    cmp     dword ptr [r12 + UI_OPEN_MENU], 0
    jl      11f
    mov     dword ptr [r12 + UI_OPEN_MENU], -1
    mov     dword ptr [r12 + UI_OPEN_SUB], -1
    jmp     1f
11: # Esc toggles Windowed <-> Fullscreen!
    movzx   edi, byte ptr [r12 + UI_FULLSCREEN]
    xor     edi, 1
    call    set_fullscreen
1:
    mov     r14d, 1
    cmp     byte ptr [r12 + UI_FF_HELD], 0
    je      2f
    mov     r14d, 2
    jmp     .run_frames
2:  mov     eax, dword ptr [r12 + UI_SPEED]
    cmp     eax, 100
    jge     .run_frames
    add     dword ptr [r12 + UI_SPEED_ACC], eax
    cmp     dword ptr [r12 + UI_SPEED_ACC], 100
    jge     3f
    xor     r14d, r14d
    jmp     .run_frames
3:  sub     dword ptr [r12 + UI_SPEED_ACC], 100

.run_frames:
    test    r14d, r14d
    jz      .draw_play_vp
    mov     rdi, r12
    call    ui_audio_prepare
    test    eax, eax
    js      .audio_pause
    mov     rdi, qword ptr [r12 + UI_GB]
    movzx   esi, byte ptr [r12 + UI_JOYPAD]
    rol     sil, 4              # UI mapping order -> raw core button/direction order
    call    milogb_set_joypad
    mov     rdi, qword ptr [r12 + UI_GB]
    call    milogb_run_frame
    inc     dword ptr [r12 + UI_FRAME_CNT]
    mov     rdi, r12
    call    ui_audio_push
    test    eax, eax
    js      .audio_pause
    dec     r14d
    jnz     .run_frames
    jmp     .draw_play_vp
.audio_pause:
    mov     dword ptr [r12 + UI_MODE], UI_MODE_PAUSE
    mov     rdi, r12
    lea     rsi, [rip + str_audio_pause]
    call    ui_toast

.draw_play_vp:
    mov     rdi, qword ptr [r12 + UI_GB]
    call    milogb_get_framebuffer
    mov     rdi, r12
    mov     rsi, rax
    call    ui_draw_gb_viewport
    jmp     .draw_chrome

# --- PAUSE MODE ---
.mode_pause:
    test    r13d, UI_ACT_MENU
    jz      .render_pause
    movzx   edi, byte ptr [r12 + UI_FULLSCREEN]
    xor     edi, 1
    call    set_fullscreen
.render_pause:
    cmp     byte ptr [r12 + UI_ROM_LOADED], 0
    je      1f
    mov     rdi, qword ptr [r12 + UI_GB]
    call    milogb_get_framebuffer
    mov     rdi, r12
    mov     rsi, rax
    call    ui_draw_gb_viewport
    jmp     .draw_chrome
1:  mov     rdi, r12
    call    ui_draw_welcome

.draw_chrome:
    mov     rdi, r12
    call    ui_draw_desktop_status
    mov     rdi, r12
    call    ui_draw_menu_bar

.present_frame:
    cmp     dword ptr [r12 + UI_BACKEND], UI_BACKEND_X11
    jne     1f
    mov     rdi, r12
    call    ui_x11_present
    jmp     2f
1:  cmp     dword ptr [r12 + UI_BACKEND], UI_BACKEND_TTY
    jne     2f
    mov     rdi, r12
    call    ui_tty_present
2:
    cmp     dword ptr [r12 + UI_TOAST_FRAMES], 0
    je      3f
    dec     dword ptr [r12 + UI_TOAST_FRAMES]
3:  inc     dword ptr [r12 + UI_TOTAL_FRAMES]

    mov     eax, dword ptr [r12 + UI_HEADLESS_LIMIT]
    test    eax, eax
    jz      .pace_frame
    cmp     dword ptr [r12 + UI_TOTAL_FRAMES], eax
    jae     .cleanup
    jmp     .main_loop

.pace_frame:
    mov     eax, SYS_CLOCK_GETTIME
    mov     edi, CLOCK_MONOTONIC
    lea     rsi, [rip + ts_now]
    syscall
    mov     rax, qword ptr [rip + ts_now]
    imul    rax, 1000000000
    add     rax, qword ptr [rip + ts_now + 8]
    mov     rcx, rax
    sub     rcx, qword ptr [r12 + UI_FPS_START_NS]
    cmp     rcx, 1000000000
    jb      .do_sleep
    push    rax
    mov     eax, dword ptr [r12 + UI_FRAME_CNT]
    imul    rax, 1000000000
    xor     edx, edx
    div     rcx
    mov     dword ptr [r12 + UI_FPS], eax
    pop     rax
    mov     dword ptr [r12 + UI_FRAME_CNT], 0
    mov     qword ptr [r12 + UI_FPS_START_NS], rax

.do_sleep:
    mov     rax, qword ptr [r12 + UI_NEXT_FRAME_NSEC]
    add     rax, FRAME_PERIOD_NS
    cmp     rax, 1000000000
    jb      1f
    sub     rax, 1000000000
    inc     qword ptr [r12 + UI_NEXT_FRAME_SEC]
1:  mov     qword ptr [r12 + UI_NEXT_FRAME_NSEC], rax
    # Rebase only after a substantial host stall; never skip a guest frame.
    mov     rcx, qword ptr [rip + ts_now]
    sub     rcx, qword ptr [r12 + UI_NEXT_FRAME_SEC]
    imul    rcx, 1000000000
    add     rcx, qword ptr [rip + ts_now + 8]
    sub     rcx, rax
    cmp     rcx, 250000000
    jle     .sleep_retry
    mov     rax, qword ptr [rip + ts_now]
    mov     qword ptr [r12 + UI_NEXT_FRAME_SEC], rax
    mov     rax, qword ptr [rip + ts_now + 8]
    mov     qword ptr [r12 + UI_NEXT_FRAME_NSEC], rax
.sleep_retry:
    mov     eax, SYS_CLOCK_NANOSLEEP
    mov     edi, CLOCK_MONOTONIC
    mov     esi, TIMER_ABSTIME
    lea     rdx, [r12 + UI_NEXT_FRAME_SEC]
    xor     r10d, r10d
    syscall
    cmp     eax, -4
    je      .sleep_retry
    jmp     .main_loop

.cleanup:
    cmp     byte ptr [r12 + UI_DUMP_UI_PATH], 0
    je      1f
    mov     rdi, r12
    lea     rsi, [r12 + UI_DUMP_UI_PATH]
    call    ui_dump_ppm
1:  mov     rdi, r12
    call    ui_pad_close
    mov     rdi, r12
    call    ui_audio_close
    cmp     dword ptr [r12 + UI_BACKEND], UI_BACKEND_X11
    jne     2f
    mov     rdi, r12
    call    ui_x11_close
    jmp     3f
2:  cmp     dword ptr [r12 + UI_BACKEND], UI_BACKEND_TTY
    jne     3f
    mov     rdi, r12
    call    ui_tty_close
3:  mov     rdi, qword ptr [r12 + UI_GB]
    test    rdi, rdi
    jz      4f
    call    milogb_destroy
4:  xor     edi, edi
    mov     eax, SYS_EXIT
    syscall

.exit_err:
    mov     edi, 1
    mov     eax, SYS_EXIT
    syscall
