.intel_syntax noprefix
.include "core/defs.inc"
.include "frontend/ui/ui_defs.inc"

# ==============================================================================
# MiloGB UI — Data Directory, Input Config & Gamepad Auto-Detect (Pure x86-64 GAS)
# - Stores all emulator files under $HOME/.local/share/HodgkinsStudios/MiloGB/
# - Linux /dev/input/js0..3 raw joystick auto-detect & KBD/PAD auto-switch
# - Keyboard & Gamepad remapping screen (Reset Default, Save, Unassign, Return)
# - Zero external dependencies (raw Linux syscalls only)
# ==============================================================================

.section .rodata
dir_local:      .asciz "/.local"
dir_share:      .asciz "/.local/share"
dir_hs:         .asciz "/.local/share/HodgkinsStudios"
dir_mgb:        .asciz "/.local/share/HodgkinsStudios/MiloGB"
dir_fallback:   .asciz ".local/share/HodgkinsStudios/MiloGB"
sub_savestate:  .asciz "/SaveState"
sub_shots:      .asciz "/Screenshots"
sub_config:     .asciz "/config"
cfg_rel_path:   .asciz "/config/input.cfg"
cfg_magic_old:  .ascii "MGBCFG1\0"
cfg_magic:      .ascii "MGBCFG2\0"

js_dev0:        .asciz "/dev/input/js0"
js_dev1:        .asciz "/dev/input/js1"
js_dev2:        .asciz "/dev/input/js2"
js_dev3:        .asciz "/dev/input/js3"
.align 8
js_devs:        .quad js_dev0, js_dev1, js_dev2, js_dev3

# Default DMG keybinds (Linux X11 evdev keycodes)
# Order: 0=RIGHT, 1=LEFT, 2=UP, 3=DOWN, 4=A, 5=B, 6=SELECT, 7=START
def_kbd_map:
    .long 114, 113, 111, 116, 52, 53, 22, 36, 56, 28, 72, 74
# Default gamepad buttons (0..7). D-pad also reads axes 0/1 & hat axes 6/7.
# 0xFF = axis-handled fallback, button numbers 0..15 for A/B/Select/Start.
def_pad_map:
    .long 14, 13, 11, 12, 0, 1, 6, 7, -1, -1, -1, -1

str_ic_title:   .asciz "INPUT CONFIGURATION"
str_ic_tab_k:   .asciz "KEYBOARD"
str_ic_tab_p:   .asciz "GAMEPAD"
str_ic_pad_on:  .asciz "PAD: CONNECTED"
str_ic_pad_off: .asciz "PAD: NONE (AUTO)"
str_ic_wait_k:  .asciz "PRESS KEY..."
str_ic_wait_p:  .asciz "PRESS BTN..."
str_ic_none:    .asciz "UNBOUND"
str_ic_b_rst:   .asciz "RESET DEFAULT"
str_ic_b_sav:   .asciz "SAVE"
str_ic_b_clr:   .asciz "UNASSIGN"
str_ic_b_ret:   .asciz "RETURN"

str_btn_0:      .asciz "D-PAD RIGHT"
str_btn_1:      .asciz "D-PAD LEFT"
str_btn_2:      .asciz "D-PAD UP"
str_btn_3:      .asciz "D-PAD DOWN"
str_btn_4:      .asciz "BUTTON A"
str_btn_5:      .asciz "BUTTON B"
str_btn_6:      .asciz "SELECT"
str_btn_7:      .asciz "START"
str_btn_8:      .asciz "REWIND (HOLD)"
str_btn_9:      .asciz "FAST FORWARD (HOLD)"
str_btn_10:     .asciz "SAVE STATE"
str_btn_11:     .asciz "LOAD STATE"
.align 8
btn_names:
    .quad str_btn_0, str_btn_1, str_btn_2, str_btn_3
    .quad str_btn_4, str_btn_5, str_btn_6, str_btn_7
    .quad str_btn_8, str_btn_9, str_btn_10, str_btn_11

str_toast_cfg_s: .asciz "Input config saved!"
str_toast_cfg_r: .asciz "Input reset to default"
str_toast_cfg_fail: .asciz "Binding save failed"
str_toast_conflict: .asciz "Binding in use or reserved"
str_toast_cfg_u: .asciz "Binding cleared"
str_toast_pad_c: .asciz "Gamepad connected!"

# Human-readable key labels for common evdev codes
str_k_up:    .asciz "UP"
str_k_dn:    .asciz "DOWN"
str_k_lt:    .asciz "LEFT"
str_k_rt:    .asciz "RIGHT"
str_k_z:     .asciz "Z"
str_k_x:     .asciz "X"
str_k_ret:   .asciz "ENTER"
str_k_bksp:  .asciz "BKSP"
str_k_rsh:   .asciz "RSHIFT"
str_k_spc:   .asciz "SPACE"
str_k_w:     .asciz "W"
str_k_a:     .asciz "A"
str_k_s:     .asciz "S"
str_k_d:     .asciz "D"
str_k_b:     .asciz "B"
str_k_t:     .asciz "T"
str_k_f6:    .asciz "F6"
str_k_f8:    .asciz "F8"
str_k_code:  .asciz "KEY "
str_p_btn:   .asciz "BTN "

.bss
.align 8
.global ui_kbd_map
.global ui_pad_map
ui_kbd_map:     .space INPUT_BIND_COUNT*4       # 8 x uint32 evdev keycodes
ui_pad_map:     .space INPUT_BIND_COUNT*4       # 8 x uint32 joystick button indices
cfg_file_buf:   .space 105       # 8 magic + 32 kbd + 32 pad
js_ev_buf:      .space 16
ic_tmp_path:    .space 320
ic_num_buf:     .space 16
pad_scan_tick:  .long 0

.text
.global ui_data_init
.global ui_build_data_path
.global ui_input_init
.global ui_input_save
.global ui_input_reset_defaults
.global ui_pad_poll
.global ui_pad_close
.global ui_draw_input_cfg
.global ui_handle_input_cfg_click
.global ui_handle_input_cfg_key

# mkdir helper: rdi=path
do_mkdir:
    mov     eax, SYS_MKDIR
    mov     esi, MKDIR_MODE_755
    syscall
    ret

# append string [rsi] to [rdi], updating rdi to point at NUL terminator
ic_strcat:
    xor     ecx, ecx
1:  mov     al, byte ptr [rsi + rcx]
    mov     byte ptr [rdi], al
    test    al, al
    jz      2f
    inc     rdi
    inc     ecx
    jmp     1b
2:  ret

# ------------------------------------------------------------------------------
# ui_data_init(state [rdi])
# Sets UI_DATA_DIR to "$HOME/.local/share/HodgkinsStudios/MiloGB" and creates
# SaveState/, Screenshots/, config/ subdirectories.
# ------------------------------------------------------------------------------
ui_data_init:
    push    rbx
    push    r12
    mov     r12, rdi

    lea     rsi, [r12 + UI_HOME_ENV]
    cmp     byte ptr [rsi], 0
    je      .di_fallback

    # Create parent dirs step-by-step under $HOME
    lea     rbx, [rip + sub_list_home]
    xor     r10d, r10d
.di_loop:
    cmp     r10d, 4
    jge     .di_set_dir
    push    r10
    lea     rdi, [rip + ic_tmp_path]
    lea     rsi, [r12 + UI_HOME_ENV]
    call    ic_strcat
    pop     r10
    push    r10
    lea     rax, [rip + sub_list_home]
    mov     rsi, qword ptr [rax + r10*8]
    call    ic_strcat
    lea     rdi, [rip + ic_tmp_path]
    call    do_mkdir
    pop     r10
    inc     r10d
    jmp     .di_loop

.di_set_dir:
    lea     rdi, [r12 + UI_DATA_DIR]
    lea     rsi, [rip + ic_tmp_path]
    call    ic_strcat
    jmp     .di_subdirs

.di_fallback:
    lea     rdi, [rip + f_d0]
    call    do_mkdir
    lea     rdi, [rip + f_d1]
    call    do_mkdir
    lea     rdi, [rip + f_d2]
    call    do_mkdir
    lea     rdi, [rip + dir_fallback]
    call    do_mkdir
    lea     rdi, [r12 + UI_DATA_DIR]
    lea     rsi, [rip + dir_fallback]
    call    ic_strcat

.di_subdirs:
    xor     r10d, r10d
.di_sub_loop:
    cmp     r10d, 3
    jge     .di_done
    push    r10
    lea     rdi, [rip + ic_tmp_path]
    lea     rsi, [r12 + UI_DATA_DIR]
    call    ic_strcat
    pop     r10
    push    r10
    lea     rax, [rip + sub_list_app]
    mov     rsi, qword ptr [rax + r10*8]
    call    ic_strcat
    lea     rdi, [rip + ic_tmp_path]
    call    do_mkdir
    pop     r10
    inc     r10d
    jmp     .di_sub_loop
.di_done:
    pop     r12
    pop     rbx
    ret

.section .rodata
f_d0: .asciz ".local"
f_d1: .asciz ".local/share"
f_d2: .asciz ".local/share/HodgkinsStudios"
.align 8
sub_list_home: .quad dir_local, dir_share, dir_hs, dir_mgb
sub_list_app:  .quad sub_savestate, sub_shots, sub_config

.text
# ------------------------------------------------------------------------------
# ui_build_data_path(state [rdi], dst [rsi], suffix [rdx])
# Writes "<UI_DATA_DIR><suffix>" into dst.
# ------------------------------------------------------------------------------
ui_build_data_path:
    push    rdx
    lea     r8, [rdi + UI_DATA_DIR]
    mov     rdi, rsi
    mov     rsi, r8
    call    ic_strcat
    pop     rsi
    call    ic_strcat
    ret

# ------------------------------------------------------------------------------
# ui_input_reset_defaults(state [rdi])
# ------------------------------------------------------------------------------
ui_input_reset_defaults:
    lea     rsi, [rip + def_kbd_map]
    lea     rdx, [rip + ui_kbd_map]
    mov     ecx, INPUT_BIND_COUNT
1:  mov     eax, dword ptr [rsi]
    mov     dword ptr [rdx], eax
    add     rsi, 4
    add     rdx, 4
    dec     ecx
    jnz     1b
    lea     rsi, [rip + def_pad_map]
    lea     rdx, [rip + ui_pad_map]
    mov     ecx, INPUT_BIND_COUNT
2:  mov     eax, dword ptr [rsi]
    mov     dword ptr [rdx], eax
    add     rsi, 4
    add     rdx, 4
    dec     ecx
    jnz     2b
    ret

# ------------------------------------------------------------------------------
# ui_input_init(state [rdi]) — load defaults, then override from input.cfg
# ------------------------------------------------------------------------------
ui_input_init:
    push    rbx
    push    r12
    mov     r12, rdi
    mov     dword ptr [r12 + UI_PAD_FD], -1
    mov     byte  ptr [r12 + UI_PAD_ACTIVE], 0
    mov     byte  ptr [r12 + UI_ACTIVE_DEV], 0
    mov     byte  ptr [r12 + UI_KBD_JOYPAD], 0xFF
    mov     byte  ptr [r12 + UI_PAD_JOYPAD], 0xFF

    call    ui_input_reset_defaults

    # Try opening <data_dir>/config/input.cfg
    mov     rdi, r12
    lea     rsi, [rip + ic_tmp_path]
    lea     rdx, [rip + cfg_rel_path]
    call    ui_build_data_path

    lea     rdi,[rip+ic_tmp_path]
    lea     rsi,[rip+cfg_file_buf]
    mov     edx,105
    call    ui_read_bounded
    cmp     eax,72
    je      .legacy_cfg
    cmp     eax,104
    jne     .ii_done
    lea     rdi,[rip+cfg_file_buf]
    lea     rsi,[rip+cfg_magic]
    mov     ecx,8
    repe cmpsb
    jne .ii_done
    mov ebx,INPUT_BIND_COUNT
    jmp .cfg_validate
.legacy_cfg:
    lea     rdi,[rip+cfg_file_buf]
    lea     rsi,[rip+cfg_magic_old]
    mov     ecx,8
    repe cmpsb
    jne .ii_done
    mov ebx,8
.cfg_validate:
    # Validate before committing either device map.
    lea rsi,[rip+cfg_file_buf+8]
    xor ecx,ecx
.validate_keys:
    cmp ecx,ebx
    jae .validate_pad_start
    mov eax,dword ptr [rsi+rcx*4]
    test eax,eax
    jz 1f
    cmp eax,8
    jb .ii_done
    cmp eax,255
    ja .ii_done
1:  inc ecx
    jmp .validate_keys
.validate_pad_start:
    lea rdi,[rsi+rbx*4]
    xor ecx,ecx
.validate_pad:
    cmp ecx,ebx
    jae .commit_cfg
    mov eax,dword ptr [rdi+rcx*4]
    cmp eax,-1
    je 2f
    cmp eax,255
    ja .ii_done
2:  inc ecx
    jmp .validate_pad
.commit_cfg:
    lea rdi,[rip+ui_kbd_map]
    mov ecx,ebx
    rep movsd
    lea rdi,[rip+ui_pad_map]
    mov ecx,ebx
    rep movsd
    cmp ebx,8
    jne .ii_done
    # Legacy 255 meant unbound/axis-handled. Its modern sentinel is -1.
    lea rdi,[rip+ui_pad_map]
    mov ecx,8
1:  cmp dword ptr [rdi],255
    jne 2f
    mov dword ptr [rdi],-1
2:  add rdi,4
    dec ecx
    jnz 1b

.ii_done:
    pop     r12
    pop     rbx
    ret

# ------------------------------------------------------------------------------
# ui_input_save(state [rdi])
# ------------------------------------------------------------------------------
ui_input_save:
    push    rbx
    push    r12
    mov     r12, rdi

    lea rdi,[rip+cfg_file_buf]
    lea rsi,[rip+cfg_magic]
    mov ecx,8
    rep movsb
    lea rsi,[rip+ui_kbd_map]
    mov ecx,INPUT_BIND_COUNT
    rep movsd
    lea rsi,[rip+ui_pad_map]
    mov ecx,INPUT_BIND_COUNT
    rep movsd
    mov rdi,r12
    lea rsi,[rip+ic_tmp_path]
    lea rdx,[rip+cfg_rel_path]
    call ui_build_data_path
    lea rdi,[rip+ic_tmp_path]
    lea rsi,[rip+cfg_file_buf]
    mov edx,104
    call ui_write_atomic
    test eax,eax
    jnz .is_fail
    mov rdi,r12
    lea rsi,[rip+str_toast_cfg_s]
    call ui_toast
    jmp .is_done
.is_fail:
    mov rdi,r12
    lea rsi,[rip+str_toast_cfg_fail]
    call ui_toast
.is_done:
    pop     r12
    pop     rbx
    ret

# ------------------------------------------------------------------------------
# ui_pad_poll(state [rdi]) — Linux /dev/input/js0..3 auto-detect & poll
# Updates UI_PAD_JOYPAD and auto-switches UI_ACTIVE_DEV=1 on activity.
# ------------------------------------------------------------------------------
ui_pad_poll:
    push    rbx
    push    r12
    mov     r12, rdi

    mov     ebx, dword ptr [r12 + UI_PAD_FD]
    test    ebx, ebx
    jns     .pp_read

    # Periodically probe /dev/input/js0..js3 (every 60 frames)
    inc     dword ptr [rip + pad_scan_tick]
    cmp     dword ptr [rip + pad_scan_tick], 60
    jb      .pp_done
    mov     dword ptr [rip + pad_scan_tick], 0

    xor     ecx, ecx
.pp_probe:
    cmp     ecx, 4
    jge     .pp_done
    push    rcx
    lea     rax, [rip + js_devs]
    mov     rdi, qword ptr [rax + rcx*8]
    mov     eax, SYS_OPEN
    mov     esi, (O_RDONLY | O_NONBLOCK)
    xor     edx, edx
    syscall
    pop     rcx
    test    rax, rax
    jns     .pp_found
    inc     ecx
    jmp     .pp_probe
.pp_found:
    mov     dword ptr [r12 + UI_PAD_FD], eax
    mov     byte  ptr [r12 + UI_PAD_ACTIVE], 1
    mov     ebx, eax
    mov     rdi, r12
    lea     rsi, [rip + str_toast_pad_c]
    call    ui_toast

.pp_read:
    mov     eax, SYS_READ
    mov     edi, ebx
    lea     rsi, [rip + js_ev_buf]
    mov     edx, 8
    syscall
    cmp     rax,8
    je      .pp_event
    cmp     rax,-4
    je      .pp_read
    cmp     rax,-11
    je      .pp_done
    mov     rdi,r12
    call    ui_pad_close
    jmp     .pp_done
.pp_event:

    # struct js_event: u32 time (0), i16 value (4), u8 type (6), u8 number (7)
    movsx   r8d, word ptr [rip + js_ev_buf + 4]   # value
    movzx   r9d, byte ptr [rip + js_ev_buf + 6]   # type
    movzx   r10d, byte ptr [rip + js_ev_buf + 7]  # number
    and     r9d, 0x7F                             # strip JS_EVENT_INIT (0x80)

    cmp     r9d, 1                                # JS_EVENT_BUTTON
    je      .pp_btn
    cmp     r9d, 2                                # JS_EVENT_AXIS
    je      .pp_axis
    jmp     .pp_read

 .pp_btn:
    # Input-config capture consumes actual press; initial-state events cannot
    # bind a control or fire save/load while a device is attaching.
    test r8d,r8d
    jz .pad_game
    mov byte ptr [r12+UI_ACTIVE_DEV],1
    test byte ptr [rip+js_ev_buf+6],0x80
    jnz .pad_game
    cmp dword ptr [r12+UI_MODE],UI_MODE_INPUT_CFG
    jne .pad_game
    cmp byte ptr [r12+UI_INPUT_TAB],1
    jne .pp_read
    cmp byte ptr [r12+UI_INPUT_WAIT],1
    jne .pp_read
    mov rdi,r12
    mov esi,r10d
    call ui_bind_assign
    jmp .pp_read
.pad_game:
    lea rsi,[rip+ui_pad_map]
    xor ecx,ecx
.pp_mloop:
    cmp ecx,INPUT_BIND_COUNT
    jge .pp_read
    cmp r10d,dword ptr [rsi+rcx*4]
    jne .pp_mnext
    cmp ecx,8
    jae .pad_hot
    mov eax,1
    shl eax,cl
    test r8d,r8d
    jz .pp_rel
    not al
    and byte ptr [r12+UI_PAD_JOYPAD],al
    jmp .pp_mnext
.pp_rel:
    or byte ptr [r12+UI_PAD_JOYPAD],al
    jmp .pp_mnext
.pad_hot:
    # A distinct four-bit held mask, independent of the guest joypad.
    test byte ptr [rip+js_ev_buf+6],0x80
    jnz .pp_mnext
    cmp dword ptr [r12+UI_MODE],UI_MODE_INPUT_CFG
    je .pp_mnext
    push rcx
    sub ecx,8
    mov eax,1
    shl eax,cl
    test r8d,r8d
    jz .pad_hot_up
    test byte ptr [r12+UI_PAD_HOT],al
    jnz .pad_hot_done
    or byte ptr [r12+UI_PAD_HOT],al
    cmp eax,HOT_SAVE
    jne 1f
    or dword ptr [r12+UI_PAD_ACTIONS],UI_ACT_SAVE
1:  cmp eax,HOT_LOAD
    jne .pad_hot_done
    or dword ptr [r12+UI_PAD_ACTIONS],UI_ACT_LOAD
    jmp .pad_hot_done
.pad_hot_up:
    not al
    and byte ptr [r12+UI_PAD_HOT],al
.pad_hot_done:
    pop rcx
.pp_mnext:
    inc ecx
    jmp .pp_mloop

.pp_axis:
    # Axis 0 / 6 = X (Left/Right), Axis 1 / 7 = Y (Up/Down)
    cmp     r10d, 0
    je      .ax_x
    cmp     r10d, 6
    je      .ax_x
    cmp     r10d, 1
    je      .ax_y
    cmp     r10d, 7
    je      .ax_y
    jmp     .pp_read
.ax_x:
    or      byte ptr [r12 + UI_PAD_JOYPAD], (JOY_LEFT | JOY_RIGHT)
    cmp     r8d, -16000
    jge     1f
    and     byte ptr [r12 + UI_PAD_JOYPAD], ~JOY_LEFT
    mov     byte ptr [r12 + UI_ACTIVE_DEV], 1
    jmp     .pp_read
1:  cmp     r8d, 16000
    jle     .pp_read
    and     byte ptr [r12 + UI_PAD_JOYPAD], ~JOY_RIGHT
    mov     byte ptr [r12 + UI_ACTIVE_DEV], 1
    jmp     .pp_read
.ax_y:
    or      byte ptr [r12 + UI_PAD_JOYPAD], (JOY_UP | JOY_DOWN)
    cmp     r8d, -16000
    jge     2f
    and     byte ptr [r12 + UI_PAD_JOYPAD], ~JOY_UP
    mov     byte ptr [r12 + UI_ACTIVE_DEV], 1
    jmp     .pp_read
2:  cmp     r8d, 16000
    jle     .pp_read
    and     byte ptr [r12 + UI_PAD_JOYPAD], ~JOY_DOWN
    mov     byte ptr [r12 + UI_ACTIVE_DEV], 1
    jmp     .pp_read

.pp_done:
    pop     r12
    pop     rbx
    ret

# ------------------------------------------------------------------------------
# ui_pad_close(state [rdi])
# ------------------------------------------------------------------------------
ui_pad_close:
    mov     eax, dword ptr [rdi + UI_PAD_FD]
    test    eax, eax
    js      1f
    push    rdi
    mov     edi, eax
    mov     eax, SYS_CLOSE
    syscall
    pop     rdi
    mov     dword ptr [rdi + UI_PAD_FD], -1
    mov     byte  ptr [rdi + UI_PAD_ACTIVE], 0
    mov     byte ptr [rdi+UI_PAD_JOYPAD],0xff
    mov     byte ptr [rdi+UI_PAD_HOT],0
    mov     byte ptr [rdi+UI_ACTIVE_DEV],0
1:  ret

# Helper: format key/button label in rax (val in eax, tab in r15b)
fmt_bind_name:
    test    r15b, r15b
    jnz     .fb_pad
    test    eax, eax
    jz      .fb_none
    cmp     eax, 111
    jne     1f
    lea     rax, [rip + str_k_up]
    ret
1:  cmp     eax, 116
    jne     2f
    lea     rax, [rip + str_k_dn]
    ret
2:  cmp     eax, 113
    jne     3f
    lea     rax, [rip + str_k_lt]
    ret
3:  cmp     eax, 114
    jne     4f
    lea     rax, [rip + str_k_rt]
    ret
4:  cmp     eax, 52
    jne     5f
    lea     rax, [rip + str_k_z]
    ret
5:  cmp     eax, 53
    jne     6f
    lea     rax, [rip + str_k_x]
    ret
6:  cmp     eax, 36
    jne     7f
    lea     rax, [rip + str_k_ret]
    ret
7:  cmp     eax, 22
    jne     8f
    lea     rax, [rip + str_k_bksp]
    ret
8:  cmp     eax, 62
    jne     9f
    lea     rax, [rip + str_k_rsh]
    ret
9:  cmp     eax, 65
    jne     10f
    lea     rax, [rip + str_k_spc]
    ret
10: cmp     eax,56
    jne 12f
    lea rax,[rip+str_k_b]
    ret
12: cmp eax,28
    jne 13f
    lea rax,[rip+str_k_t]
    ret
13: cmp eax,72
    jne 14f
    lea rax,[rip+str_k_f6]
    ret
14: cmp eax,74
    jne 15f
    lea rax,[rip+str_k_f8]
    ret
15: # Generic "KEY <num>"
    lea     rdi, [rip + ic_num_buf]
    mov     dword ptr [rdi], 0x2059454B  # "KEY "
    add     rdi, 4
    jmp     .fb_num
.fb_pad:
    cmp     eax, -1
    je      .fb_none
    lea     rdi, [rip + ic_num_buf]
    mov     dword ptr [rdi], 0x204E5442  # "BTN "
    add     rdi, 4
 .fb_num:
    xor edx,edx
    mov ecx,100
    div ecx
    test eax,eax
    jz 1f
    add al,'0'
    mov byte ptr [rdi],al
    inc rdi
    mov r8d,1
    jmp 2f
1:  xor r8d,r8d
2:  mov eax,edx
    xor edx,edx
    mov ecx,10
    div ecx
    test eax,eax
    jnz 3f
    test r8d,r8d
    jz 4f
3:  add al,'0'
    mov byte ptr [rdi],al
    inc rdi
4:  add dl,'0'
    mov byte ptr [rdi],dl
    mov byte ptr [rdi+1],0
    lea rax,[rip+ic_num_buf]
    ret
.fb_none:
    lea     rax, [rip + str_ic_none]
    ret

# ------------------------------------------------------------------------------
# ui_draw_input_cfg(state [rdi]) — full-screen Input Configuration view
# Uses theme colors via ui_get_theme_ptr exported from ui_theme.s
# ------------------------------------------------------------------------------
ui_draw_input_cfg:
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

    # Surface fill
    mov     rdi, r12
    xor     esi, esi
    xor     edx, edx
    mov     ecx, r14d
    mov     r8d, r15d
    mov     r9d, dword ptr [r13 + 0]
    call    ui_draw_fill_rect

    # Panel box (56, 46, win_w-112, win_h-92)
    lea     ecx, [r14d - 112]
    lea     r8d, [r15d - 92]
    mov     rdi, r12
    mov     esi, 56
    mov     edx, 46
    mov     r9d, dword ptr [r13 + 4]
    call    ui_draw_fill_rect

    # Title
    mov     rdi, r12
    mov     esi, 76
    mov     edx, 62
    lea     rcx, [rip + str_ic_title]
    mov     r8d, dword ptr [r13 + 24]
    xor     r9d, r9d
    call    ui_draw_text

    # Gamepad connection badge on top-right
    lea     rcx, [rip + str_ic_pad_off]
    mov     r8d, dword ptr [r13 + 32]
    cmp     byte ptr [r12 + UI_PAD_ACTIVE], 0
    je      1f
    lea     rcx, [rip + str_ic_pad_on]
    mov     r8d, dword ptr [r13 + 36]
1:  mov     rdi, r12
    lea     esi, [r14d - 190]
    mov     edx, 62
    xor     r9d, r9d
    call    ui_draw_text

    # Tab 0: KEYBOARD (x=76, y=86, w=110, h=24)
    mov     r9d, dword ptr [r13 + 16]
    cmp     byte ptr [r12 + UI_INPUT_TAB], 0
    jne     2f
    mov     r9d, dword ptr [r13 + 24]
2:  mov     rdi, r12
    mov     esi, 76
    mov     edx, 86
    mov     ecx, 110
    mov     r8d, 24
    call    ui_draw_fill_rect
    mov     rdi, r12
    mov     esi, 107
    mov     edx, 94
    lea     rcx, [rip + str_ic_tab_k]
    mov     r8d, dword ptr [r13 + 28]
    cmp     byte ptr [r12 + UI_INPUT_TAB], 0
    jne     22f
    mov     r8d, dword ptr [r13 + 48]
22: xor     r9d, r9d
    call    ui_draw_text

    # Tab 1: GAMEPAD (x=196, y=86, w=110, h=24)
    mov     r9d, dword ptr [r13 + 16]
    cmp     byte ptr [r12 + UI_INPUT_TAB], 1
    jne     3f
    mov     r9d, dword ptr [r13 + 24]
3:  mov     rdi, r12
    mov     esi, 196
    mov     edx, 86
    mov     ecx, 110
    mov     r8d, 24
    call    ui_draw_fill_rect
    mov     rdi, r12
    mov     esi, 230
    mov     edx, 94
    lea     rcx, [rip + str_ic_tab_p]
    mov     r8d, dword ptr [r13 + 28]
    cmp     byte ptr [r12 + UI_INPUT_TAB], 1
    jne     33f
    mov     r8d, dword ptr [r13 + 48]
33: xor     r9d, r9d
    call    ui_draw_text

    # 12 binding rows (y = 118 + row * 19, h = 17)
    xor     ebx, ebx
.ic_row:
    cmp     ebx, INPUT_BIND_COUNT
    jge     .ic_btns
    mov     edx, ebx
    imul    edx, 19
    add     edx, 118
    push    rdx

    mov     r9d, dword ptr [r13 + 8]
    cmp     ebx, dword ptr [r12 + UI_INPUT_SEL]
    jne     .ic_row_bg
    mov     r9d, dword ptr [r13 + 20]
.ic_row_bg:
    mov     rdi, r12
    mov     esi, 76
    lea     ecx, [r14d - 152]
    mov     r8d, 17
    call    ui_draw_fill_rect

    # Left: DMG button name
    lea     rax, [rip + btn_names]
    mov     rcx, qword ptr [rax + rbx*8]
    mov     rdx, qword ptr [rsp]
    add     edx, 5
    mov     rdi, r12
    mov     esi, 92
    mov     r8d, dword ptr [r13 + 28]
    xor     r9d, r9d
    call    ui_draw_text

    # Right: active binding or "PRESS KEY..."/"PRESS BTN..."
    movzx   r15d, byte ptr [r12 + UI_INPUT_TAB]
    cmp     ebx, dword ptr [r12 + UI_INPUT_SEL]
    jne     .ic_val
    cmp     byte ptr [r12 + UI_INPUT_WAIT], 1
    jne     .ic_val
    lea     rax, [rip + str_ic_wait_k]
    test    r15b, r15b
    jz      .ic_draw_val
    lea     rax, [rip + str_ic_wait_p]
    jmp     .ic_draw_val
.ic_val:
    lea     rax, [rip + ui_kbd_map]
    test    r15b, r15b
    jz      4f
    lea     rax, [rip + ui_pad_map]
4:  mov     eax, dword ptr [rax + rbx*4]
    call    fmt_bind_name
.ic_draw_val:
    mov     rdx, qword ptr [rsp]
    add     edx, 5
    mov     rdi, r12
    lea     esi, [r14d - 220]
    mov     rcx, rax
    mov     r8d, dword ptr [r13 + 40]
    xor     r9d, r9d
    call    ui_draw_text

    pop     rdx
    inc     ebx
    jmp     .ic_row

.ic_btns:
    # 4 Bottom Action Buttons (y = 368, h = 28):
    # [RESET DEFAULT] (x=76, w=122) [SAVE] (x=212, w=96) [UNASSIGN] (x=322, w=104) [RETURN] (x=440, w=104)
    mov     rdi, r12
    mov     esi, 76
    mov     edx, 368
    mov     ecx, 122
    mov     r8d, 28
    mov     r9d, dword ptr [r13 + 16]
    call    ui_draw_fill_rect
    mov     rdi, r12
    mov     esi, 98
    mov     edx, 378
    lea     rcx, [rip + str_ic_b_rst]
    mov     r8d, dword ptr [r13 + 28]
    xor     r9d, r9d
    call    ui_draw_text

    mov     rdi, r12
    mov     esi, 212
    mov     edx, 368
    mov     ecx, 96
    mov     r8d, 28
    mov     r9d, dword ptr [r13 + 24]
    call    ui_draw_fill_rect
    mov     rdi, r12
    mov     esi, 248
    mov     edx, 378
    lea     rcx, [rip + str_ic_b_sav]
    mov     r8d, dword ptr [r13 + 48]
    xor     r9d, r9d
    call    ui_draw_text

    mov     rdi, r12
    mov     esi, 322
    mov     edx, 368
    mov     ecx, 104
    mov     r8d, 28
    mov     r9d, dword ptr [r13 + 16]
    call    ui_draw_fill_rect
    mov     rdi, r12
    mov     esi, 350
    mov     edx, 378
    lea     rcx, [rip + str_ic_b_clr]
    mov     r8d, dword ptr [r13 + 44]
    xor     r9d, r9d
    call    ui_draw_text

    mov     rdi, r12
    mov     esi, 440
    mov     edx, 368
    mov     ecx, 104
    mov     r8d, 28
    mov     r9d, dword ptr [r13 + 16]
    call    ui_draw_fill_rect
    mov     rdi, r12
    mov     esi, 474
    mov     edx, 378
    lea     rcx, [rip + str_ic_b_ret]
    mov     r8d, dword ptr [r13 + 28]
    xor     r9d, r9d
    call    ui_draw_text

    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    ret

# ------------------------------------------------------------------------------
# ui_handle_input_cfg_click(state [rdi], x [esi], y [edx]) -> eax (1=stay, 0=return)
# ------------------------------------------------------------------------------
ui_handle_input_cfg_click:
    push    r12
    mov     r12, rdi
    # Tabs (y=86..110)
    cmp     edx, 86
    jl      .hck_rows
    cmp     edx, 110
    jge     .hck_rows
    cmp     esi, 76
    jl      .hck_t1
    cmp     esi, 186
    jge     .hck_t1
    mov     byte ptr [r12 + UI_INPUT_TAB], 0
    mov     byte ptr [r12 + UI_INPUT_WAIT], 0
    jmp     .hck_stay
.hck_t1:
    cmp     esi, 196
    jl      .hck_stay
    cmp     esi, 306
    jge     .hck_stay
    mov     byte ptr [r12 + UI_INPUT_TAB], 1
    mov     byte ptr [r12 + UI_INPUT_WAIT], 0
    jmp     .hck_stay

 .hck_rows:
    cmp edx,118
    jl .hck_btns
    cmp edx,346
    jge .hck_btns
    cmp esi,76
    jl .hck_stay
    cmp esi,564
    jge .hck_stay
    lea eax,[edx-118]
    xor edx,edx
    mov ecx,19
    div ecx
    cmp eax,INPUT_BIND_COUNT
    jae .hck_stay
    cmp edx,17
    jae .hck_stay
    mov dword ptr [r12+UI_INPUT_SEL],eax
    mov byte ptr [r12+UI_INPUT_WAIT],1
    jmp .hck_stay

.hck_btns:
    cmp     edx, 368
    jl      .hck_stay
    cmp     edx, 396
    jge     .hck_stay
    # RESET DEFAULT (76..198)
    cmp     esi, 76
    jl      .hck_stay
    cmp     esi, 198
    jge     .hb_sav
    mov     rdi, r12
    call    ui_input_reset_defaults
    mov     rdi,r12
    call    ui_clear_held
    mov     byte ptr [r12 + UI_INPUT_WAIT], 0
    mov     rdi, r12
    lea     rsi, [rip + str_toast_cfg_r]
    call    ui_toast
    jmp     .hck_stay
.hb_sav:
    # SAVE (212..308)
    cmp     esi, 212
    jl      .hck_stay
    cmp     esi, 308
    jge     .hb_clr
    mov     rdi, r12
    call    ui_input_save
    mov     byte ptr [r12 + UI_INPUT_WAIT], 0
    jmp     .hck_stay
.hb_clr:
    # UNASSIGN (322..426)
    cmp     esi, 322
    jl      .hck_stay
    cmp     esi, 426
    jge     .hb_ret
    mov     eax, dword ptr [r12 + UI_INPUT_SEL]
    cmp     eax,INPUT_BIND_COUNT
    jae     .hck_stay
    lea     rcx, [rip + ui_kbd_map]
    cmp     byte ptr [r12 + UI_INPUT_TAB], 0
    je      1f
    lea     rcx, [rip + ui_pad_map]
    mov     dword ptr [rcx+rax*4],-1
    jmp     2f
1:  mov     dword ptr [rcx + rax*4], 0
2:  mov     rdi,r12
    call    ui_clear_held
    mov     byte ptr [r12 + UI_INPUT_WAIT], 0
    mov     rdi, r12
    lea     rsi, [rip + str_toast_cfg_u]
    call    ui_toast
    jmp     .hck_stay
.hb_ret:
    # RETURN (440..544)
    cmp     esi, 440
    jl      .hck_stay
    cmp     esi, 544
    jge     .hck_stay
    mov     byte ptr [r12 + UI_INPUT_WAIT], 0
    xor     eax, eax
    pop     r12
    ret
.hck_stay:
    mov     eax, 1
    pop     r12
    ret

# ------------------------------------------------------------------------------
# ui_handle_input_cfg_key(state [rdi], keycode [esi])
# Assigns pressed keycode if in Keyboard capture mode.
# ------------------------------------------------------------------------------
ui_handle_input_cfg_key:
    cmp byte ptr [rdi+UI_INPUT_TAB],0
    jne 1f
    cmp byte ptr [rdi+UI_INPUT_WAIT],1
    jne 1f
    jmp ui_bind_assign
1:  ret

# Clear both held host masks on assignment/modal boundaries, without
# affecting guest state until the next normal frame.
.global ui_clear_held
ui_clear_held:
    mov byte ptr [rdi+UI_KBD_JOYPAD],0xff
    mov byte ptr [rdi+UI_PAD_JOYPAD],0xff
    mov byte ptr [rdi+UI_KBD_HOT],0
    mov byte ptr [rdi+UI_PAD_HOT],0
    mov byte ptr [rdi+UI_RW_HELD],0
    mov byte ptr [rdi+UI_FF_HELD],0
    mov dword ptr [rdi+UI_PAD_ACTIONS],0
    ret

# Reject duplicate/reserved assignments, retaining existing map on failure.
ui_bind_assign:
    mov eax,dword ptr [rdi+UI_INPUT_SEL]
    cmp eax,INPUT_BIND_COUNT
    jae .bind_bad
    cmp byte ptr [rdi+UI_INPUT_TAB],1
    je .bind_pad
    cmp esi,8
    jb .bind_bad
    cmp esi,255
    ja .bind_bad
    cmp esi,9                    # Escape
    je .bind_bad
    cmp esi,67                   # F1
    je .bind_bad
    cmp esi,69                   # F3
    je .bind_bad
    cmp esi,71                   # F5
    je .bind_bad
    cmp esi,75                   # F9
    je .bind_bad
    cmp esi,76                   # F10
    je .bind_bad
    cmp esi,24                   # Q
    je .bind_bad
    cmp esi,27                   # R
    je .bind_bad
    cmp esi,58                   # M
    je .bind_bad
    lea rdx,[rip+ui_kbd_map]
    jmp .bind_check
.bind_pad:
    cmp esi,255
    ja .bind_bad
    lea rdx,[rip+ui_pad_map]
.bind_check:
    xor ecx,ecx
1:  cmp ecx,INPUT_BIND_COUNT
    jae .bind_ok
    cmp ecx,eax
    je 2f
    cmp dword ptr [rdx+rcx*4],esi
    je .bind_bad
2:  inc ecx
    jmp 1b
.bind_ok:
    mov dword ptr [rdx+rax*4],esi
    mov byte ptr [rdi+UI_INPUT_WAIT],0
    jmp ui_clear_held
.bind_bad:
    lea rsi,[rip+str_toast_conflict]
    jmp ui_toast
