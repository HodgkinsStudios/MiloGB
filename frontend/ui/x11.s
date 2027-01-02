.intel_syntax noprefix
.include "core/defs.inc"
.include "frontend/ui/ui_defs.inc"

# ==============================================================================
# MiloGB UI — Pure X11 Wire Protocol Client (Zero Dependencies, No libX11)
# Connects directly to /tmp/.X11-unix/X<N> (or abstract socket fallback) over
# AF_UNIX SOCK_STREAM. Supports MIT-MAGIC-COOKIE-1 auth via $XAUTHORITY or
# $HOME/.Xauthority, CreateWindow, CreateGC, WM_NAME, WM_DELETE_WINDOW,
# MapWindow, ConfigureWindow, chunked 32-bit ZPixmap PutImage, and events.
# ==============================================================================

.equ X11_OP_CREATE_WINDOW,    1
.equ X11_OP_MAP_WINDOW,       8
.equ X11_OP_CONFIGURE_WINDOW, 12
.equ X11_OP_INTERN_ATOM,      16
.equ X11_OP_CHANGE_PROPERTY,  18
.equ X11_OP_CREATE_GC,        55
.equ X11_OP_PUT_IMAGE,        72

.equ X11_CW_BACK_PIXEL,       0x00000002
.equ X11_CW_EVENT_MASK,       0x00000800
.equ X11_EVENT_MASK,          0x0022804F  # KeyPress|KeyRelease|ButtonPress|ButtonRelease|PointerMotion|Exposure|StructureNotify

.equ X11_ATOM_STRING,         31
.equ X11_ATOM_WM_NAME,        39
.equ X11_ATOM_ATOM,           4

.equ EAGAIN,                  -11
.equ POLLOUT,                 0x0004

# UI_ACT_* constants imported from ui_defs.inc

.section .rodata
x11_sock_pfx:      .asciz "/tmp/.X11-unix/X"
x11_xauth_suffix:  .asciz "/.Xauthority"
x11_mit_cookie:    .ascii "MIT-MAGIC-COOKIE-1"
.equ x11_mit_cookie_len, 18
x11_title:         .ascii "MiloGB - Pure ASM GB    "
.equ x11_title_len, 24
x11_wm_protocols:  .ascii "WM_PROTOCOLS"
.equ x11_wm_protocols_len, 12
x11_wm_delete:     .ascii "WM_DELETE_WINDOW"
.equ x11_wm_delete_len, 16
x11_net_wm_state:  .ascii "_NET_WM_STATE"
.equ x11_net_wm_state_len, 13
x11_net_fs:        .ascii "_NET_WM_STATE_FULLSCREEN"
.equ x11_net_fs_len, 24

msg_x11_nodisp:    .ascii "milogb: X11 DISPLAY not set or unsupported\n"
.equ msg_x11_nodisp_len, (. - msg_x11_nodisp)
msg_x11_conn:      .ascii "milogb: X11 socket connect failed\n"
.equ msg_x11_conn_len, (. - msg_x11_conn)
msg_x11_rej:       .ascii "milogb: X11 setup rejected: "
.equ msg_x11_rej_len, (. - msg_x11_rej)
msg_nl:            .ascii "\n"
msg_x11_stall: .ascii "milogb: display connection stalled or disconnected\n"
.equ msg_x11_stall_len, (. - msg_x11_stall)

.bss
.align 16
x11_menu_snapshot: .space UI_FB_MAX_W*UI_MENU_BAR_H*4
x11_status_snapshot: .space UI_FB_MAX_W*UI_STATUS_H*4
.align 8
x11_buf:           .space 65536
x11_ev_buf:        .space 4096
x11_ev_partial:    .long 0
x11_sockaddr:      .space 110
x11_pollfd:        .space 8
.align 16
x11_iov:           .space 257*16
x11_disp_str:      .space 16
x11_disp_len:      .long 0
x11_xauth_buf:     .space 8192
x11_auth_data:     .space 64
x11_auth_data_len: .long 0
x11_auth_name_ok:  .long 0

.text
.global ui_x11_init
.global ui_x11_present
.global ui_x11_resize
.global ui_x11_poll_events
.global ui_x11_close
.global ui_x11_set_fullscreen

# Print short stderr message: rsi=ptr, edx=len
x11_stderr:
    mov     eax, SYS_WRITE
    mov     edi, STDERR
    syscall
    ret

# Write exact [rdx] bytes from [rsi] to fd [edi], retrying on -EAGAIN.
x11_write_all:
    push    rbx
    push    r12
    push    r13
    mov     ebx, edi
    mov     r12, rsi
    mov     r13, rdx
.wa_loop:
    test    r13, r13
    jz      .wa_ok
    mov     eax, SYS_WRITE
    mov     edi, ebx
    mov     rsi, r12
    mov     rdx, r13
    syscall
    cmp     rax, -4
    je      .wa_loop
    cmp     rax, EAGAIN
    je      .wa_wait
    test    rax, rax
    jle     .wa_err
    add     r12, rax
    sub     r13, rax
    jmp     .wa_loop
.wa_wait:
    lea     rdi, [rip + x11_pollfd]
    mov     dword ptr [rdi + 0], ebx
    mov     word  ptr [rdi + 4], POLLOUT
    mov     word  ptr [rdi + 6], 0
    mov     eax, SYS_POLL
    mov     esi, 1
    mov     edx, 2000               # bounded wait for a temporarily stalled display
    syscall
    cmp     eax,-4
    je      .wa_wait
    test    eax, eax
    jg      .wa_loop
    jmp     .wa_err
.wa_ok:
    xor     eax, eax
    pop     r13
    pop     r12
    pop     rbx
    ret
.wa_err:
    mov     eax, -1
    pop     r13
    pop     r12
    pop     rbx
    ret

# Write both image vectors, remaining in the exact wire sequence across
# partial writes and interrupted syscalls. A timeout terminates the UI rather
# than emitting a subsequent request into an incomplete X11 packet.
x11_write_image:
    push rbx
    push r12
    push r13
    mov ebx, edi
    mov r12, rsi
    mov r13d, edx
.vi_loop:
    mov eax, 20                    # writev
    mov edi, ebx
    mov rsi, r12
    mov edx, r13d
    syscall
    cmp rax, -4
    je .vi_loop
    cmp rax, EAGAIN
    je .vi_wait
    test rax, rax
    jle .vi_fail
.vi_advance:
    cmp rax, [r12+8]
    jb .vi_partial
    sub rax, [r12+8]
    add r12, 16
    dec r13d
    jz .vi_ok
    test rax, rax
    jnz .vi_advance
    jmp .vi_loop
.vi_partial:
    add [r12], rax
    sub [r12+8], rax
    jmp .vi_loop
.vi_wait:
    lea rdi, [rip + x11_pollfd]
    mov dword ptr [rdi], ebx
    mov dword ptr [rdi+4], POLLOUT
    mov eax, SYS_POLL
    mov esi, 1
    mov edx, 2000
    syscall
    cmp eax, -4
    je .vi_wait
    test eax, eax
    jg .vi_loop
.vi_fail:
    mov eax, -1
    jmp .vi_ret
.vi_ok:
    xor eax, eax
.vi_ret:
    pop r13
    pop r12
    pop rbx
    ret

# Read exact [rdx] bytes into [rsi] from fd [edi]. Returns 0 on ok, -1 on err.
x11_read_all:
    push    rbx
    push    r12
    push    r13
    mov     ebx, edi
    mov     r12, rsi
    mov     r13, rdx
.ra_loop:
    test    r13, r13
    jz      .ra_ok
    mov     eax, SYS_READ
    mov     edi, ebx
    mov     rsi, r12
    mov     rdx, r13
    syscall
    test    rax, rax
    jle     .ra_err
    add     r12, rax
    sub     r13, rax
    jmp     .ra_loop
.ra_ok:
    xor     eax, eax
    pop     r13
    pop     r12
    pop     rbx
    ret
.ra_err:
    mov     eax, -1
    pop     r13
    pop     r12
    pop     rbx
    ret

# Read big-endian uint16 from [rsi] into eax and advance rsi by 2
read_be16:
    movzx   eax, byte ptr [rsi]
    shl     eax, 8
    movzx   ecx, byte ptr [rsi + 1]
    or      eax, ecx
    add     rsi, 2
    ret

# Load MIT-MAGIC-COOKIE-1 from $XAUTHORITY or $HOME/.Xauthority into x11_auth_data.
# Uses x11_disp_str / x11_disp_len to prefer matching display number.
x11_load_xauth:
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15
    mov     r12, rdi
    mov     dword ptr [rip + x11_auth_data_len], 0
    mov     dword ptr [rip + x11_auth_name_ok], 0

    # Determine path in UI_PATH_BUF
    lea     rsi, [r12 + UI_XAUTH_PATH]
    cmp     byte ptr [rsi], 0
    jne     .xa_open

    lea     rsi, [r12 + UI_HOME_ENV]
    cmp     byte ptr [rsi], 0
    je      .xa_done
    lea     rdi, [r12 + UI_PATH_BUF]
    xor     ecx, ecx
1:  mov     al, byte ptr [rsi + rcx]
    test    al, al
    jz      2f
    mov     byte ptr [rdi + rcx], al
    inc     ecx
    cmp     ecx, 480
    jl      1b
2:  lea     r8, [rip + x11_xauth_suffix]
    xor     edx, edx
3:  mov     al, byte ptr [r8 + rdx]
    mov     byte ptr [rdi + rcx], al
    test    al, al
    jz      4f
    inc     ecx
    inc     edx
    cmp     ecx, 510
    jl      3b
    mov     byte ptr [rdi + rcx], 0
4:  lea     rsi, [r12 + UI_PATH_BUF]

.xa_open:
    mov     eax, SYS_OPEN
    mov     rdi, rsi
    mov     esi, O_RDONLY
    xor     edx, edx
    syscall
    test    rax, rax
    js      .xa_done
    mov     ebx, eax

    mov     eax, SYS_READ
    mov     edi, ebx
    lea     rsi, [rip + x11_xauth_buf]
    mov     edx, 8192
    syscall
    mov     r13, rax                # bytes read

    mov     eax, SYS_CLOSE
    mov     edi, ebx
    syscall

    test    r13, r13
    jle     .xa_done

    lea     rsi, [rip + x11_xauth_buf]
    lea     r14, [rsi + r13]        # end ptr
    xor     r15d, r15d              # best_score: 0=none, 1=fallback cookie, 2=exact disp match

.xa_rec:
    lea     rax, [rsi + 10]
    cmp     rax, r14
    ja      .xa_done

    # family (u16be)
    call    read_be16
    mov     r8d, eax                # family

    # address
    call    read_be16
    add     rsi, rax
    cmp     rsi, r14
    jae     .xa_done

    # number (display string)
    call    read_be16
    mov     r9, rsi                 # num ptr
    mov     r10d, eax               # num len
    add     rsi, rax
    cmp     rsi, r14
    jae     .xa_done

    # name
    call    read_be16
    mov     r11, rsi                # name ptr
    mov     ebx, eax                # name len
    add     rsi, rax
    cmp     rsi, r14
    jae     .xa_done

    # data
    call    read_be16
    mov     rcx, rax                # data len
    mov     rdx, rsi                # data ptr
    add     rsi, rax
    cmp     rsi, r14
    ja      .xa_done

    # Check name == "MIT-MAGIC-COOKIE-1" (18 bytes) and 0 < data_len <= 64
    cmp     ebx, x11_mit_cookie_len
    jne     .xa_rec
    test    ecx, ecx
    jz      .xa_rec
    cmp     ecx, 64
    ja      .xa_rec

    push    rsi
    push    rcx
    lea     rdi, [rip + x11_mit_cookie]
    mov     rsi, r11
    mov     ecx, x11_mit_cookie_len
    repe    cmpsb
    pop     rcx
    pop     rsi
    jne     .xa_rec

    # Compute match score: 2 if num matches x11_disp_str (or num_len==0), else 1
    mov     eax, 1
    test    r10d, r10d
    jz      .xa_score2
    cmp     r10d, dword ptr [rip + x11_disp_len]
    jne     .xa_chk_score
    push    rsi
    push    rcx
    lea     rdi, [rip + x11_disp_str]
    mov     rsi, r9
    mov     ecx, r10d
    repe    cmpsb
    pop     rcx
    pop     rsi
    jne     .xa_chk_score
.xa_score2:
    mov     eax, 2
.xa_chk_score:
    cmp     eax, r15d
    jle     .xa_rec
    mov     r15d, eax
    mov     dword ptr [rip + x11_auth_data_len], ecx
    mov     dword ptr [rip + x11_auth_name_ok], 1
    push    rsi
    lea     rdi, [rip + x11_auth_data]
    mov     rsi, rdx
    rep     movsb
    pop     rsi
    cmp     r15d, 2
    jne     .xa_rec

.xa_done:
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    ret

# InternAtom helper: edi=fd, rsi=name ptr, edx=name len -> eax=atom ID (0 on fail)
x11_intern_atom:
    push    rbx
    push    r12
    push    r13
    mov     ebx, edi
    mov     r12, rsi
    mov     r13d, edx

    mov     r8d, r13d
    add     r8d, 3
    and     r8d, -4
    mov     r9d, r8d
    shr     r9d, 2
    add     r9d, 2

    lea     rdi, [rip + x11_buf]
    xor     eax, eax
    mov     ecx, 64
    rep     stosb

    lea     rdi, [rip + x11_buf]
    mov     byte ptr [rdi + 0], X11_OP_INTERN_ATOM
    mov     byte ptr [rdi + 1], 0
    mov     word ptr [rdi + 2], r9w
    mov     word ptr [rdi + 4], r13w
    mov     word ptr [rdi + 6], 0

    lea     rdi, [rdi + 8]
    mov     rsi, r12
    mov     ecx, r13d
    rep     movsb

    mov     edi, ebx
    lea     rsi, [rip + x11_buf]
    mov     edx, r9d
    shl     edx, 2
    call    x11_write_all
    test    eax, eax
    jnz     .ia_fail

.ia_read:
    mov     edi, ebx
    lea     rsi, [rip + x11_buf]
    mov     edx, 32
    call    x11_read_all
    test    eax, eax
    jnz     .ia_fail
    lea     rsi, [rip + x11_buf]
    movzx   eax, byte ptr [rsi]
    cmp     eax, 1
    je      .ia_got
    cmp     eax, 0
    je      .ia_fail
    jmp     .ia_read
.ia_got:
    mov     eax, dword ptr [rsi + 8]
    pop     r13
    pop     r12
    pop     rbx
    ret
.ia_fail:
    xor     eax, eax
    pop     r13
    pop     r12
    pop     rbx
    ret

# ------------------------------------------------------------------------------
# ui_x11_init(state [rdi]) -> eax (0=ok, -1=fail)
# ------------------------------------------------------------------------------
ui_x11_init:
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15
    mov     r12, rdi
    mov     dword ptr [r12 + UI_X11_FD], -1

    # Check UI_DISPLAY_ENV starts with ':'
    lea     rsi, [r12 + UI_DISPLAY_ENV]
    cmp     byte ptr [rsi], ':'
    jne     .x11_nodisp
    inc     rsi
    movzx   eax, byte ptr [rsi]
    cmp     eax, '0'
    jb      .x11_nodisp
    cmp     eax, '9'
    ja      .x11_nodisp

    # Save display number digits into x11_disp_str
    lea     rdi, [rip + x11_disp_str]
    xor     ecx, ecx
.sv_disp:
    mov     al, byte ptr [rsi + rcx]
    cmp     al, '0'
    jb      .sv_done
    cmp     al, '9'
    ja      .sv_done
    mov     byte ptr [rdi + rcx], al
    inc     ecx
    cmp     ecx, 12
    jl      .sv_disp
.sv_done:
    mov     byte ptr [rdi + rcx], 0
    mov     dword ptr [rip + x11_disp_len], ecx

    # Load MIT-MAGIC-COOKIE-1 if available
    mov     rdi, r12
    call    x11_load_xauth

    # Build filesystem sockaddr_un: /tmp/.X11-unix/X<N>
    lea     rdi, [rip + x11_sockaddr]
    xor     eax, eax
    mov     ecx, 110
    rep     stosb
    lea     rdi, [rip + x11_sockaddr]
    mov     word ptr [rdi], AF_UNIX
    add     rdi, 2
    lea     r8, [rip + x11_sock_pfx]
.cp_pfx:
    mov     al, byte ptr [r8]
    test    al, al
    jz      .cp_disp
    mov     byte ptr [rdi], al
    inc     r8
    inc     rdi
    jmp     .cp_pfx
.cp_disp:
    lea     rsi, [rip + x11_disp_str]
.cp_d2:
    mov     al, byte ptr [rsi]
    test    al, al
    jz      .disp_done
    mov     byte ptr [rdi], al
    inc     rsi
    inc     rdi
    jmp     .cp_d2
.disp_done:
    mov     byte ptr [rdi], 0
    lea     r8, [rip + x11_sockaddr]
    sub     rdi, r8
    inc     rdi
    mov     r13, rdi                # addrlen

    # socket(AF_UNIX, SOCK_STREAM, 0)
    mov     eax, SYS_SOCKET
    mov     edi, AF_UNIX
    mov     esi, SOCK_STREAM
    xor     edx, edx
    syscall
    test    rax, rax
    js      .x11_conn_err
    mov     ebx, eax

    # Try filesystem socket first
    mov     eax, SYS_CONNECT
    mov     edi, ebx
    lea     rsi, [rip + x11_sockaddr]
    mov     rdx, r13
    syscall
    test    rax, rax
    jns     .x11_connected

    # Fallback: Linux abstract namespace socket "\0/tmp/.X11-unix/X<N>"
    lea     rdi, [rip + x11_sockaddr]
    xor     eax, eax
    mov     ecx, 110
    rep     stosb
    lea     rdi, [rip + x11_sockaddr]
    mov     word ptr [rdi], AF_UNIX
    mov     byte ptr [rdi + 2], 0
    add     rdi, 3
    lea     r8, [rip + x11_sock_pfx]
1:  mov     al, byte ptr [r8]
    test    al, al
    jz      2f
    mov     byte ptr [rdi], al
    inc     r8
    inc     rdi
    jmp     1b
2:  lea     rsi, [rip + x11_disp_str]
3:  mov     al, byte ptr [rsi]
    test    al, al
    jz      4f
    mov     byte ptr [rdi], al
    inc     rsi
    inc     rdi
    jmp     3b
4:  lea     r8, [rip + x11_sockaddr]
    sub     rdi, r8
    mov     r13, rdi

    mov     eax, SYS_CONNECT
    mov     edi, ebx
    lea     rsi, [rip + x11_sockaddr]
    mov     rdx, r13
    syscall
    test    rax, rax
    js      .x11_close_conn_err

.x11_connected:
    # Build X11 setup request (with MIT-MAGIC-COOKIE-1 if loaded)
    lea     rdi, [rip + x11_buf]
    xor     eax, eax
    mov     ecx, 128
    rep     stosb

    lea     rdi, [rip + x11_buf]
    mov     byte ptr [rdi + 0], 'l'
    mov     byte ptr [rdi + 1], 0
    mov     word ptr [rdi + 2], 11
    mov     word ptr [rdi + 4], 0

    mov     edx, 12
    cmp     dword ptr [rip + x11_auth_name_ok], 0
    je      .send_setup

    mov     word ptr [rdi + 6], x11_mit_cookie_len    # 18 (pad4 = 20)
    mov     eax, dword ptr [rip + x11_auth_data_len]
    mov     word ptr [rdi + 8], ax                    # data_len
    mov     word ptr [rdi + 10], 0

    # Copy name at offset 12 (20 bytes padded)
    lea     rdi, [rip + x11_buf + 12]
    lea     rsi, [rip + x11_mit_cookie]
    mov     ecx, x11_mit_cookie_len
    rep     movsb

    # Copy data at offset 32 (pad4(data_len))
    mov     eax, dword ptr [rip + x11_auth_data_len]
    lea     rdi, [rip + x11_buf + 32]
    lea     rsi, [rip + x11_auth_data]
    mov     ecx, eax
    rep     movsb

    add     eax, 3
    and     eax, -4
    lea     edx, [eax + 32]

.send_setup:
    mov     edi, ebx
    lea     rsi, [rip + x11_buf]
    call    x11_write_all
    test    eax, eax
    jnz     .x11_close_fail

    # Read 8-byte setup reply header
    mov     edi, ebx
    lea     rsi, [rip + x11_buf]
    mov     edx, 8
    call    x11_read_all
    test    eax, eax
    jnz     .x11_close_fail

    lea     rsi, [rip + x11_buf]
    cmp     byte ptr [rsi + 0], 1   # success == 1
    je      .x11_setup_ok

    # Print X11 rejection reason to stderr
    push    rsi
    lea     rsi, [rip + msg_x11_rej]
    mov     edx, msg_x11_rej_len
    call    x11_stderr
    pop     rsi
    movzx   r14d, byte ptr [rsi + 1] # reason length
    movzx   edx, word ptr [rsi + 6]  # additional len * 4
    shl     edx, 2
    cmp     edx, 512
    jbe     1f
    mov     edx, 512
1:  test    edx, edx
    jz      2f
    mov     edi, ebx
    lea     rsi, [rip + x11_buf + 8]
    call    x11_read_all
    lea     rsi, [rip + x11_buf + 8]
    mov     edx, r14d
    call    x11_stderr
2:  lea     rsi, [rip + msg_nl]
    mov     edx, 1
    call    x11_stderr
    jmp     .x11_close_fail

.x11_setup_ok:
    movzx   edx, word ptr [rsi + 6]
    shl     edx, 2
    cmp     edx, 65000
    ja      .x11_close_fail
    mov     edi, ebx
    lea     rsi, [rip + x11_buf + 8]
    call    x11_read_all
    test    eax, eax
    jnz     .x11_close_fail

    # Parse setup reply body (starts at x11_buf + 8)
    lea     rsi, [rip + x11_buf + 8]
    mov     eax, dword ptr [rsi + 4]      # resource_id_base
    mov     dword ptr [r12 + UI_X11_ID_BASE], eax
    inc     eax
    mov     dword ptr [r12 + UI_X11_WID], eax
    inc     eax
    mov     dword ptr [r12 + UI_X11_GC], eax

    movzx   eax, word ptr [rsi + 18]      # maximum_request_length (in 4-byte units)
    test    eax, eax
    jnz     1f
    mov     eax, 16384
1:  shl     eax, 2
    cmp     eax, 60000
    jbe     2f
    mov     eax, 60000
2:  mov     dword ptr [r12 + UI_X11_MAXREQ], eax

    movzx   ecx, word ptr [rsi + 16]      # vendor_length
    add     ecx, 3
    and     ecx, -4
    movzx   edx, byte ptr [rsi + 21]      # number_of_formats
    shl     edx, 3
    lea     r14, [rsi + 32]
    add     r14, rcx
    add     r14, rdx                      # r14 -> SCREEN #0

    movzx eax,word ptr [r14+20]
    mov dword ptr [r12+UI_MON_W],eax
    movzx eax,word ptr [r14+22]
    mov dword ptr [r12+UI_MON_H],eax
    mov     eax, dword ptr [r14 + 0]      # root window
    mov     dword ptr [r12 + UI_X11_ROOT], eax
    mov     eax, dword ptr [r14 + 32]     # root visual
    mov     dword ptr [r12 + UI_X11_VISUAL], eax
    movzx   eax, byte ptr [r14 + 38]      # root depth
    mov     byte ptr [r12 + UI_X11_DEPTH], al

    mov     dword ptr [r12 + UI_X11_FD], ebx

    # Fit initial window to known monitor dimensions, reserving room
    # for decorations whenever available. Unspecified setup sizes leave
    # the requested desktop geometry unchanged.
    mov eax,dword ptr [r12+UI_MON_W]
    cmp eax,UI_BASE_W+32
    jb 1f
    sub eax,32
    cmp dword ptr [r12+UI_WIN_W],eax
    jbe 1f
    mov dword ptr [r12+UI_WIN_W],eax
1:  mov eax,dword ptr [r12+UI_MON_H]
    cmp eax,UI_BASE_H+48
    jb 2f
    sub eax,48
    cmp dword ptr [r12+UI_WIN_H],eax
    jbe 2f
    mov dword ptr [r12+UI_WIN_H],eax
2:
    mov     r14d, dword ptr [r12 + UI_WIN_W]
    mov     r15d, dword ptr [r12 + UI_WIN_H]
    mov     dword ptr [r12 + UI_X11_WIN_W], r14d
    mov     dword ptr [r12 + UI_X11_WIN_H], r15d

    # CreateWindow (40 bytes)
    lea     rdi, [rip + x11_buf]
    movzx   eax, byte ptr [r12 + UI_X11_DEPTH]
    mov     byte ptr [rdi + 0], X11_OP_CREATE_WINDOW
    mov     byte ptr [rdi + 1], al
    mov     word ptr [rdi + 2], 10
    mov     eax, dword ptr [r12 + UI_X11_WID]
    mov     dword ptr [rdi + 4], eax
    mov     eax, dword ptr [r12 + UI_X11_ROOT]
    mov     dword ptr [rdi + 8], eax
    mov     word ptr [rdi + 12], 0
    mov     word ptr [rdi + 14], 0
    mov     word ptr [rdi + 16], r14w
    mov     word ptr [rdi + 18], r15w
    mov     word ptr [rdi + 20], 0
    mov     word ptr [rdi + 22], 1        # InputOutput
    mov     eax, dword ptr [r12 + UI_X11_VISUAL]
    mov     dword ptr [rdi + 24], eax
    mov     dword ptr [rdi + 28], (X11_CW_BACK_PIXEL | X11_CW_EVENT_MASK)
    mov     dword ptr [rdi + 32], 0x00101820
    mov     dword ptr [rdi + 36], X11_EVENT_MASK
    mov     edi, ebx
    lea     rsi, [rip + x11_buf]
    mov     edx, 40
    call    x11_write_all
    test    eax, eax
    jnz     .x11_close_fail

    # CreateGC (16 bytes)
    lea     rdi, [rip + x11_buf]
    mov     byte ptr [rdi + 0], X11_OP_CREATE_GC
    mov     byte ptr [rdi + 1], 0
    mov     word ptr [rdi + 2], 4
    mov     eax, dword ptr [r12 + UI_X11_GC]
    mov     dword ptr [rdi + 4], eax
    mov     eax, dword ptr [r12 + UI_X11_WID]
    mov     dword ptr [rdi + 8], eax
    mov     dword ptr [rdi + 12], 0
    mov     edi, ebx
    lea     rsi, [rip + x11_buf]
    mov     edx, 16
    call    x11_write_all
    test    eax, eax
    jnz     .x11_close_fail

    # ChangeProperty: WM_NAME
    lea     rdi, [rip + x11_buf]
    mov     byte ptr [rdi + 0], X11_OP_CHANGE_PROPERTY
    mov     byte ptr [rdi + 1], 0
    mov     word ptr [rdi + 2], 12
    mov     eax, dword ptr [r12 + UI_X11_WID]
    mov     dword ptr [rdi + 4], eax
    mov     dword ptr [rdi + 8], X11_ATOM_WM_NAME
    mov     dword ptr [rdi + 12], X11_ATOM_STRING
    mov     byte ptr [rdi + 16], 8
    mov     byte ptr [rdi + 17], 0
    mov     word ptr [rdi + 18], 0
    mov     dword ptr [rdi + 20], x11_title_len
    lea     rdi, [rdi + 24]
    lea     rsi, [rip + x11_title]
    mov     ecx, x11_title_len
    rep     movsb
    mov     edi, ebx
    lea     rsi, [rip + x11_buf]
    mov     edx, 48
    call    x11_write_all

    # InternAtom WM_PROTOCOLS & WM_DELETE_WINDOW
    mov     edi, ebx
    lea     rsi, [rip + x11_wm_protocols]
    mov     edx, x11_wm_protocols_len
    call    x11_intern_atom
    mov     dword ptr [r12 + UI_X11_PROTO_WM], eax
    mov     r14d, eax

    mov     edi, ebx
    lea     rsi, [rip + x11_wm_delete]
    mov     edx, x11_wm_delete_len
    call    x11_intern_atom
    mov     dword ptr [r12 + UI_X11_DEL_WIN], eax
    mov     r15d, eax

    mov     edi, ebx
    lea     rsi, [rip + x11_net_wm_state]
    mov     edx, x11_net_wm_state_len
    call    x11_intern_atom
    mov     dword ptr [r12 + UI_X11_NET_WM_STATE], eax

    mov     edi, ebx
    lea     rsi, [rip + x11_net_fs]
    mov     edx, x11_net_fs_len
    call    x11_intern_atom
    mov     dword ptr [r12 + UI_X11_NET_FS], eax

    test    r14d, r14d
    jz      .skip_proto
    test    r15d, r15d
    jz      .skip_proto
    lea     rdi, [rip + x11_buf]
    mov     byte ptr [rdi + 0], X11_OP_CHANGE_PROPERTY
    mov     byte ptr [rdi + 1], 0
    mov     word ptr [rdi + 2], 7
    mov     eax, dword ptr [r12 + UI_X11_WID]
    mov     dword ptr [rdi + 4], eax
    mov     dword ptr [rdi + 8], r14d
    mov     dword ptr [rdi + 12], X11_ATOM_ATOM
    mov     byte ptr [rdi + 16], 32
    mov     byte ptr [rdi + 17], 0
    mov     word ptr [rdi + 18], 0
    mov     dword ptr [rdi + 20], 1
    mov     dword ptr [rdi + 24], r15d
    mov     edi, ebx
    lea     rsi, [rip + x11_buf]
    mov     edx, 28
    call    x11_write_all
.skip_proto:

    # MapWindow (8 bytes)
    lea     rdi, [rip + x11_buf]
    mov     byte ptr [rdi + 0], X11_OP_MAP_WINDOW
    mov     byte ptr [rdi + 1], 0
    mov     word ptr [rdi + 2], 2
    mov     eax, dword ptr [r12 + UI_X11_WID]
    mov     dword ptr [rdi + 4], eax
    mov     edi, ebx
    lea     rsi, [rip + x11_buf]
    mov     edx, 8
    call    x11_write_all
    test    eax, eax
    jnz     .x11_close_fail

    # Set socket non-blocking
    mov     eax, SYS_FCNTL
    mov     edi, ebx
    mov     esi, F_GETFL
    xor     edx, edx
    syscall
    test    rax, rax
    js      .x11_ok
    or      eax, O_NONBLOCK
    mov     edx, eax
    mov     eax, SYS_FCNTL
    mov     edi, ebx
    mov     esi, F_SETFL
    syscall

.x11_ok:
    xor     eax, eax
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    ret

.x11_nodisp:
    lea     rsi, [rip + msg_x11_nodisp]
    mov     edx, msg_x11_nodisp_len
    call    x11_stderr
    jmp     .x11_fail
.x11_close_conn_err:
    mov     eax, SYS_CLOSE
    mov     edi, ebx
    syscall
.x11_conn_err:
    lea     rsi, [rip + msg_x11_conn]
    mov     edx, msg_x11_conn_len
    call    x11_stderr
    jmp     .x11_fail
.x11_close_fail:
    mov     eax, SYS_CLOSE
    mov     edi, ebx
    syscall
.x11_fail:
    mov     dword ptr [r12 + UI_X11_FD], -1
    mov     eax, -1
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    ret

# ------------------------------------------------------------------------------
# ui_x11_resize(state [rdi], width [esi], height [edx])
# ------------------------------------------------------------------------------
ui_x11_resize:
    mov     eax, dword ptr [rdi + UI_X11_FD]
    test    eax, eax
    js      .rz_ret
    cmp     esi, dword ptr [rdi + UI_X11_WIN_W]
    jne     .rz_do
    cmp     edx, dword ptr [rdi + UI_X11_WIN_H]
    je      .rz_ret
.rz_do:
    mov     dword ptr [rdi + UI_X11_WIN_W], esi
    mov     dword ptr [rdi + UI_X11_WIN_H], edx
    push    rbx
    mov     ebx, eax
    lea     r8, [rip + x11_buf]
    mov     byte ptr [r8 + 0], X11_OP_CONFIGURE_WINDOW
    mov     byte ptr [r8 + 1], 0
    mov     word ptr [r8 + 2], 5
    mov     eax, dword ptr [rdi + UI_X11_WID]
    mov     dword ptr [r8 + 4], eax
    mov     word ptr [r8 + 8], 0x000C
    mov     word ptr [r8 + 10], 0
    mov     dword ptr [r8 + 12], esi
    mov     dword ptr [r8 + 16], edx
    mov     edi, ebx
    mov     rsi, r8
    mov     edx, 20
    call    x11_write_all
    pop     rbx
.rz_ret:
    ret

# ------------------------------------------------------------------------------
# ui_x11_present(state [rdi]) — chunked PutImage (32-bit ZPixmap)
# ------------------------------------------------------------------------------
ui_x11_present:
    push rbx
    push r12
    mov r12,rdi
    cmp dword ptr [r12+UI_X11_FD],0
    jl .pr_done
    cmp byte ptr [r12+UI_FULLSCREEN],0
    jne .cache_check
    mov esi,dword ptr [r12+UI_WIN_W]
    mov edx,dword ptr [r12+UI_WIN_H]
    call ui_x11_resize
.cache_check:
    # Prior pixels are reused only across identical geometry/theme/chrome.
    # Each real guest transition still has its own presentation marker.
    cmp byte ptr [r12+UI_DRAW_VIEWPORT],1
    jne .full_invalidate
    cmp dword ptr [r12+UI_MODE],UI_MODE_PLAYING
    jne .full_invalidate
    cmp dword ptr [r12+UI_OPEN_MENU],0
    jge .full_invalidate
    cmp byte ptr [r12+UI_XCACHE_VALID],1
    jne .full_cache
    mov al,byte ptr [r12+UI_THEME]
    cmp al,byte ptr [r12+UI_XCACHE_THEME]
    jne .full_cache
    mov al,byte ptr [r12+UI_SHOW_STATUS]
    cmp al,byte ptr [r12+UI_XCACHE_STATUS]
    jne .full_cache
    mov rax,qword ptr [r12+UI_WIN_W]
    cmp rax,qword ptr [r12+UI_XCACHE_DIMENSIONS]
    jne .full_cache
    mov rax,qword ptr [r12+UI_VP_X]
    cmp rax,qword ptr [r12+UI_XCACHE_RECT]
    jne .full_cache
    mov rax,qword ptr [r12+UI_VP_W]
    cmp rax,qword ptr [r12+UI_XCACHE_RECT+8]
    jne .full_cache
    xor edx,edx
    mov r8d,UI_MENU_BAR_H
    lea r9,[rip+x11_menu_snapshot]
    mov rdi,r12
    call x11_bar_changed
    test eax,eax
    jz .menu_unchanged
    xor esi,esi
    xor edx,edx
    mov ecx,dword ptr [r12+UI_WIN_W]
    mov r8d,UI_MENU_BAR_H
    mov rdi,r12
    call x11_send_region
    test eax,eax
    jnz .pr_fail
.menu_unchanged:
    # Static composition already exists on this exact X11 window. Send
    # only changed guest row runs; unchanged pixels remain identical.
    mov rdi,r12
    call x11_dirty_rows
    test eax,eax
    jnz .pr_fail
    cmp byte ptr [r12+UI_SHOW_STATUS],0
    je .pr_marker
    mov edx,dword ptr [r12+UI_WIN_H]
    sub edx,UI_STATUS_H
    mov r8d,UI_STATUS_H
    lea r9,[rip+x11_status_snapshot]
    mov rdi,r12
    call x11_bar_changed
    test eax,eax
    jz .pr_marker
    xor esi,esi
    mov edx,dword ptr [r12+UI_WIN_H]
    sub edx,UI_STATUS_H
    mov ecx,dword ptr [r12+UI_WIN_W]
    mov r8d,UI_STATUS_H
    mov rdi,r12
    call x11_send_region
    test eax,eax
    jnz .pr_fail
    jmp .pr_marker
.full_invalidate:
    mov byte ptr [r12+UI_XCACHE_VALID],0
    jmp .full_image
.full_cache:
    mov byte ptr [r12+UI_XCACHE_VALID],1
    mov al,byte ptr [r12+UI_THEME]
    mov byte ptr [r12+UI_XCACHE_THEME],al
    mov al,byte ptr [r12+UI_SHOW_STATUS]
    mov byte ptr [r12+UI_XCACHE_STATUS],al
    mov rax,qword ptr [r12+UI_WIN_W]
    mov qword ptr [r12+UI_XCACHE_DIMENSIONS],rax
    mov rax,qword ptr [r12+UI_VP_X]
    mov qword ptr [r12+UI_XCACHE_RECT],rax
    mov rax,qword ptr [r12+UI_VP_W]
    mov qword ptr [r12+UI_XCACHE_RECT+8],rax
    # Start exact snapshot epochs from every complete stable paint.
    xor edx,edx
    mov r8d,UI_MENU_BAR_H
    lea r9,[rip+x11_menu_snapshot]
    mov rdi,r12
    call x11_bar_changed
    cmp byte ptr [r12+UI_SHOW_STATUS],0
    je .full_image
    mov edx,dword ptr [r12+UI_WIN_H]
    sub edx,UI_STATUS_H
    mov r8d,UI_STATUS_H
    lea r9,[rip+x11_status_snapshot]
    mov rdi,r12
    call x11_bar_changed
.full_image:
    mov rdi,r12
    xor esi,esi
    xor edx,edx
    mov ecx,dword ptr [r12+UI_WIN_W]
    mov r8d,dword ptr [r12+UI_WIN_H]
    call x11_send_region
    test eax,eax
    jnz .pr_fail
.pr_marker:
    # NoOperation marks the completed image-update request sequence; it
    # does not synchronize the server or claim physical display timing.
    mov dword ptr [rip+x11_buf],0x0001007f
    mov edi,dword ptr [r12+UI_X11_FD]
    lea rsi,[rip+x11_buf]
    mov edx,4
    call x11_write_all
    test eax,eax
    jz .pr_done
.pr_fail:
    mov dword ptr [r12+UI_EXIT_CODE],1
    mov dword ptr [r12+UI_RUNNING],0
    lea rsi,[rip+msg_x11_stall]
    mov edx,msg_x11_stall_len
    call x11_stderr
.pr_done:
    pop r12
    pop rbx
    ret

# Compare composed opaque chrome, not parameter guesses. Identical bytes
# require no wire transfer. A changed bar is copied into its exact snapshot.
# rdi=UI, edx=y, r8d=height, r9=destination snapshot.
x11_bar_changed:
    mov eax,[rdi+UI_WIN_W]
    imul edx,eax
    imul eax,r8d
    mov r11d,eax
    lea r10,[rip+ui_backbuf]
    lea r10,[r10+rdx*4]
    mov rsi,r10
    mov rdi,r9
    mov ecx,r11d
    repe cmpsd
    jne .bar_copy
    xor eax,eax
    ret
.bar_copy:
    mov rsi,r10
    mov rdi,r9
    mov ecx,r11d
    rep movsd
    mov eax,1
    ret

# Damage runs from the composed 160x144 guest source. Pixel rectangles
# cover full scaled rows; the unchanged border remains from the full paint.
# Every guest frame still completes the normal X11 presentation marker.
x11_dirty_rows:
    push r12
    push r13
    push r14
    push r15
    mov r12,rdi
    xor r13d,r13d
    mov eax,[r12+UI_VP_H]
    xor edx,edx
    mov ecx,DMG_SCREEN_H
    div ecx
    mov r14d,eax
.dirty_find:
    cmp r13d,DMG_SCREEN_H
    jae .dirty_ok
    lea rax,[rip+ui_vp_dirty]
    cmp byte ptr [rax+r13],0
    jne .dirty_run
    inc r13d
    jmp .dirty_find
.dirty_run:
    mov r15d,r13d
1:  inc r13d
    cmp r13d,DMG_SCREEN_H
    jae 2f
    cmp byte ptr [rax+r13],0
    jne 1b
2:  mov esi,[r12+UI_VP_X]
    mov edx,r15d
    imul edx,r14d
    add edx,[r12+UI_VP_Y]
    mov ecx,[r12+UI_VP_W]
    mov r8d,r13d
    sub r8d,r15d
    imul r8d,r14d
    mov rdi,r12
    call x11_send_region
    test eax,eax
    jz .dirty_find
    jmp .dirty_ret
.dirty_ok:
    xor eax,eax
.dirty_ret:
    pop r15
    pop r14
    pop r13
    pop r12
    ret

# Rectangle transmission: two vectors for full-width strips, one vector
# per row for narrow strips. Requests remain bounded by server max length.
x11_send_region:
    push rbx
    push r12
    push r13
    push r14
    push r15
    push rbp
    sub rsp,32
    mov r12,rdi
    mov dword ptr [rsp],esi
    mov dword ptr [rsp+4],edx
    mov r13d,ecx
    mov r14d,r8d
    mov dword ptr [rsp+8],0
    mov ebx,dword ptr [r12+UI_X11_FD]
    test r13d,r13d
    jz .sr_ok
    test r14d,r14d
    jz .sr_ok
    mov eax,dword ptr [r12+UI_X11_MAXREQ]
    sub eax,64
    mov ecx,r13d
    shl ecx,2
    xor edx,edx
    div ecx
    test eax,eax
    jnz 1f
    mov eax,1
1:  cmp eax,256
    jbe 2f
    mov eax,256
2:  mov r15d,eax
.sr_loop:
    mov eax,dword ptr [rsp+8]
    cmp eax,r14d
    jae .sr_ok
    mov ebp,r14d
    sub ebp,eax
    cmp ebp,r15d
    cmova ebp,r15d
    mov eax,ebp
    imul eax,r13d
    shl eax,2
    mov dword ptr [rsp+12],eax
    add eax,24
    shr eax,2
    lea rdi,[rip+x11_buf]
    mov byte ptr [rdi],X11_OP_PUT_IMAGE
    mov byte ptr [rdi+1],2
    mov word ptr [rdi+2],ax
    mov eax,dword ptr [r12+UI_X11_WID]
    mov dword ptr [rdi+4],eax
    mov eax,dword ptr [r12+UI_X11_GC]
    mov dword ptr [rdi+8],eax
    mov word ptr [rdi+12],r13w
    mov word ptr [rdi+14],bp
    mov eax,dword ptr [r12+UI_X11_WIN_W]
    sub eax,dword ptr [r12+UI_WIN_W]
    jns 3f
    xor eax,eax
3:  shr eax,1
    add eax,dword ptr [rsp]
    mov word ptr [rdi+16],ax
    mov eax,dword ptr [r12+UI_X11_WIN_H]
    sub eax,dword ptr [r12+UI_WIN_H]
    jns 4f
    xor eax,eax
4:  shr eax,1
    add eax,dword ptr [rsp+4]
    add eax,dword ptr [rsp+8]
    mov word ptr [rdi+18],ax
    mov byte ptr [rdi+20],0
    mov al,byte ptr [r12+UI_X11_DEPTH]
    mov byte ptr [rdi+21],al
    mov word ptr [rdi+22],0
    lea rsi,[rip+x11_iov]
    mov [rsi],rdi
    mov qword ptr [rsi+8],24
    mov eax,dword ptr [rsp+4]
    add eax,dword ptr [rsp+8]
    imul eax,dword ptr [r12+UI_WIN_W]
    add eax,dword ptr [rsp]
    lea rdi,[rip+ui_backbuf]
    lea rdi,[rdi+rax*4]
    cmp r13d,dword ptr [r12+UI_WIN_W]
    jne .sr_narrow
    mov [rsi+16],rdi
    mov eax,dword ptr [rsp+12]
    mov [rsi+24],rax
    mov edx,2
    jmp .sr_write
.sr_narrow:
    mov eax,r13d
    shl eax,2
    mov r8d,dword ptr [r12+UI_WIN_W]
    shl r8d,2
    lea r9,[rsi+16]
    mov ecx,ebp
.sr_vec:
    mov [r9],rdi
    mov [r9+8],rax
    add r9,16
    add rdi,r8
    dec ecx
    jnz .sr_vec
    lea edx,[ebp+1]
.sr_write:
    mov edi,ebx
    call x11_write_image
    test eax,eax
    jnz .sr_fail
    add dword ptr [rsp+8],ebp
    jmp .sr_loop
.sr_ok:
    xor eax,eax
    jmp .sr_ret
.sr_fail:
    mov eax,-1
.sr_ret:
    add rsp,32
    pop rbp
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

# ------------------------------------------------------------------------------
ui_x11_poll_events:
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15
    mov     r12, rdi
    xor     r13d, r13d
    mov     ebx, dword ptr [r12 + UI_X11_FD]
    test    ebx, ebx
    js      .pe_done

 .pe_read:
    mov eax,SYS_READ
    mov edi,ebx
    lea rsi,[rip+x11_ev_buf]
    mov ecx,dword ptr [rip+x11_ev_partial]
    add rsi,rcx
    mov edx,32
    sub edx,ecx
    syscall
    cmp rax,-4
    je .pe_read
    cmp rax,-11
    je .pe_done
    test rax,rax
    jle .pe_disconnect
    add dword ptr [rip+x11_ev_partial],eax
    cmp dword ptr [rip+x11_ev_partial],32
    jb .pe_read
    mov dword ptr [rip+x11_ev_partial],0
    lea rsi,[rip+x11_ev_buf]
    movzx   eax, byte ptr [rsi]
    and     eax, 0x7F

    cmp     eax, 2
    je      .ev_keydown
    cmp     eax, 3
    je      .ev_keyup
    cmp     eax, 4                  # ButtonPress
    je      .ev_button
    cmp     eax, 6                  # MotionNotify
    je      .ev_motion
    cmp     eax,10
    je      .ev_focus_out
    cmp     eax,12
    je      .ev_expose
    cmp     eax,22
    je      .ev_configure
    cmp     eax, 33
    je      .ev_client
    jmp     .pe_read

 .pe_disconnect:
    mov dword ptr [r12+UI_EXIT_CODE],1
    or r13d,UI_ACT_QUIT
    jmp .pe_done
.ev_focus_out:
    mov byte ptr [r12+UI_KBD_JOYPAD],0xff
    mov byte ptr [r12+UI_KBD_HOT],0
    mov dword ptr [r12+UI_LAST_RELEASE_TIME],0
    jmp .pe_read
.ev_expose:
    mov byte ptr [r12+UI_XCACHE_VALID],0
    jmp .pe_read
.ev_configure:
    mov byte ptr [r12+UI_XCACHE_VALID],0
    mov eax,dword ptr [rsi+8]
    cmp eax,dword ptr [r12+UI_X11_WID]
    jne .pe_read
    movzx eax,word ptr [rsi+20]
    movzx ecx,word ptr [rsi+22]
    cmp eax,160
    jb .pe_read
    cmp ecx,144
    jb .pe_read
    mov dword ptr [r12+UI_X11_WIN_W],eax
    mov dword ptr [r12+UI_X11_WIN_H],ecx
    cmp eax,UI_BASE_W
    jae 1f
    mov eax,UI_BASE_W
1:  cmp ecx,UI_BASE_H
    jae 2f
    mov ecx,UI_BASE_H
2:  cmp eax,UI_FB_MAX_W
    jbe 3f
    mov eax,UI_FB_MAX_W
3:  cmp ecx,UI_FB_MAX_H
    jbe 4f
    mov ecx,UI_FB_MAX_H
4:  mov dword ptr [r12+UI_WIN_W],eax
    mov dword ptr [r12+UI_WIN_H],ecx
    jmp .pe_read

.ev_button:
    movsx   eax, word ptr [rsi + 24] # event_x
    mov     dword ptr [r12 + UI_MOUSE_X], eax
    movsx   eax, word ptr [rsi + 26] # event_y
    mov     dword ptr [r12 + UI_MOUSE_Y], eax
    cmp     byte ptr [rsi + 1], 1    # Button1 (left click)
    jne     .pe_read
    mov     byte ptr [r12 + UI_MOUSE_CLICK], 1
    or      r13d, UI_ACT_CLICK
    jmp     .pe_read

.ev_motion:
    movsx   eax, word ptr [rsi + 24]
    mov     dword ptr [r12 + UI_MOUSE_X], eax
    movsx   eax, word ptr [rsi + 26]
    mov     dword ptr [r12 + UI_MOUSE_Y], eax
    jmp     .pe_read

.ev_client:
    mov     eax, dword ptr [rsi + 8]
    cmp     eax, dword ptr [r12 + UI_X11_PROTO_WM]
    jne     .pe_read
    mov     eax, dword ptr [rsi + 12]
    cmp     eax, dword ptr [r12 + UI_X11_DEL_WIN]
    jne     .pe_read
    or      r13d, UI_ACT_QUIT
    jmp     .pe_read

.ev_keydown:
    movzx   r14d, byte ptr [rsi + 1]
    mov     r15b, 1
    jmp     .ev_handle_key
.ev_keyup:
    movzx   r14d, byte ptr [rsi + 1]
    xor     r15d, r15d

 .ev_handle_key:
    mov byte ptr [r12+UI_REPEAT_KEY],0
    test r15b,r15b
    jnz .key_press
    mov dword ptr [r12+UI_LAST_RELEASE_CODE],r14d
    mov eax,dword ptr [rsi+4]
    mov dword ptr [r12+UI_LAST_RELEASE_TIME],eax
    jmp .key_mode
.key_press:
    mov eax,dword ptr [rsi+4]
    test eax,eax
    jz 1f
    cmp eax,dword ptr [r12+UI_LAST_RELEASE_TIME]
    jne 1f
    cmp r14d,dword ptr [r12+UI_LAST_RELEASE_CODE]
    jne 1f
    mov byte ptr [r12+UI_REPEAT_KEY],1
1:  mov dword ptr [r12+UI_LAST_RELEASE_TIME],0
    mov dword ptr [r12+UI_LAST_KEYCODE],r14d
    mov byte ptr [r12+UI_ACTIVE_DEV],0
.key_mode:
    cmp dword ptr [r12+UI_MODE],UI_MODE_PATH_ENTRY
    jne .key_config_check
    test r15b,r15b
    jz .pe_read
    movzx edx,word ptr [rsi+28]
    mov rdi,r12
    mov esi,r14d
    call ui_path_key
    or r13d,eax
    jmp .pe_read
.key_config_check:
    cmp dword ptr [r12+UI_MODE],UI_MODE_INPUT_CFG
    jne .key_normal
    test r15b,r15b
    jz .pe_read
    cmp r14d,9
    je .menu_key
    cmp byte ptr [r12+UI_INPUT_WAIT],1
    jne .key_cfg_nav
    mov rdi,r12
    mov esi,r14d
    call ui_handle_input_cfg_key
    jmp .pe_read
.key_cfg_nav:
    cmp r14d,111
    je .hk_special
    cmp r14d,116
    je .hk_special
    cmp r14d,113
    je .hk_special
    cmp r14d,114
    je .hk_special
    cmp r14d,36
    je .hk_special
    jmp .pe_read
.key_normal:
    # First check dynamic ui_kbd_map[0..7] -> JOY_RIGHT..JOY_START
    lea     rsi, [rip + ui_kbd_map]
    xor     edx, edx
.hk_map:
    cmp     edx, INPUT_BIND_COUNT
    jge     .hk_special
    mov     eax, dword ptr [rsi + rdx*4]
    test    eax, eax
    jz      .hk_mnext
    cmp     r14d, eax
    jne     .hk_mnext
    cmp     edx,8
    jae     .hk_transport
    mov     ecx, edx
    mov     edi, 1
    shl     edi, cl
    movzx   eax, byte ptr [r12 + UI_KBD_JOYPAD]
    test    r15b, r15b
    jz      .hk_mrel
    mov     ecx, edi
    not     cl
    and     al, cl
    mov     byte ptr [r12 + UI_KBD_JOYPAD], al
    jmp     .hk_mnext
.hk_mrel:
    or      al, dil
    mov     byte ptr [r12 + UI_KBD_JOYPAD], al
 .hk_transport:
    mov ecx,edx
    sub ecx,8
    mov eax,1
    shl eax,cl
    test r15b,r15b
    jz .hk_hot_release
    test byte ptr [r12+UI_KBD_HOT],al
    jnz .hk_mnext
    or byte ptr [r12+UI_KBD_HOT],al
    cmp byte ptr [r12+UI_REPEAT_KEY],1
    je .hk_mnext
    cmp dword ptr [r12+UI_MODE],UI_MODE_PLAYING
    je 1f
    cmp dword ptr [r12+UI_MODE],UI_MODE_PAUSE
    jne .hk_mnext
1:  cmp eax,HOT_SAVE
    jne 2f
    or r13d,UI_ACT_SAVE
2:  cmp eax,HOT_LOAD
    jne .hk_mnext
    or r13d,UI_ACT_LOAD
    jmp .hk_mnext
.hk_hot_release:
    not al
    and byte ptr [r12+UI_KBD_HOT],al
.hk_mnext:
    inc     edx
    jmp     .hk_map

.hk_special:
    # Navigation & hotkeys (independent of joypad remap)
    cmp     r14d, 111               # Up arrow
    jne     1f
    test    r15b, r15b
    jz      .pe_read
    or      r13d, UI_ACT_UP
    jmp     .pe_read
1:  cmp     r14d, 116               # Down arrow
    jne     2f
    test    r15b, r15b
    jz      .pe_read
    or      r13d, UI_ACT_DOWN
    jmp     .pe_read
2:  cmp     r14d, 113               # Left arrow
    jne     3f
    test    r15b, r15b
    jz      .pe_read
    or      r13d, UI_ACT_LEFT
    jmp     .pe_read
3:  cmp     r14d, 114               # Right arrow
    jne     4f
    test    r15b, r15b
    jz      .pe_read
    or      r13d, UI_ACT_RIGHT
    jmp     .pe_read
4:  cmp     r14d, 36                # Enter -> confirm
    jne     5f
    test    r15b, r15b
    jz      .pe_read
    or      r13d, UI_ACT_CONFIRM
    jmp     .pe_read
5:  cmp     r14d, 9                 # Escape -> close modal / toggle fullscreen
    je      .menu_key
    cmp     r14d, 67                # F1 -> Open ROM
    je      .open_rom_key
    cmp     r14d, 69                # F3 -> Reset
    je      .rst_key
    cmp     r14d, 71                # F5 -> Pause / Resume
    je      .pause_key
    cmp     r14d, 75                # F9 -> Screenshot
    je      .shot_key
    cmp     r14d, 76                # F10 -> Toggle File menu
    je      .mtog_key
    cmp     r14d, 58                # M -> Mute
    je      .mute_key
    cmp     r14d, 27                # R -> Reset
    je      .rst_key
    cmp     r14d, 24                # Q -> Quit
    je      .quit_key
    jmp     .pe_read
.pause_key:
    test    r15b, r15b
    jz      .pe_read
    or      r13d, UI_ACT_PAUSE
    jmp     .pe_read

.sel_key:
    mov     ecx, JOY_SELECT
    jmp     .joy_apply
.menu_key:
    test    r15b, r15b
    jz      .pe_read
    or      r13d, UI_ACT_MENU
    jmp     .pe_read
.open_rom_key:
    test    r15b, r15b
    jz      .pe_read
    or      r13d, UI_ACT_OPEN_ROM
    jmp     .pe_read
.shot_key:
    test    r15b, r15b
    jz      .pe_read
    or      r13d, UI_ACT_SHOT
    jmp     .pe_read
.mtog_key:
    test    r15b, r15b
    jz      .pe_read
    or      r13d, UI_ACT_MENU_TOGGLE
    jmp     .pe_read
.pal_key:
    test    r15b, r15b
    jz      .pe_read
    or      r13d, UI_ACT_PALETTE
    jmp     .pe_read
.mute_key:
    test    r15b, r15b
    jz      .pe_read
    or      r13d, UI_ACT_MUTE
    jmp     .pe_read
.rst_key:
    test    r15b, r15b
    jz      .pe_read
    or      r13d, UI_ACT_RESET
    jmp     .pe_read
.quit_key:
    test    r15b, r15b
    jz      .pe_read
    or      r13d, UI_ACT_QUIT
    jmp     .pe_read

.joy_apply:
    movzx   eax, byte ptr [r12 + UI_JOYPAD]
    test    r15b, r15b
    jz      .joy_rel
    not     cl
    and     al, cl
    mov     byte ptr [r12 + UI_JOYPAD], al
    jmp     .pe_read
.joy_rel:
    or      al, cl
    mov     byte ptr [r12 + UI_JOYPAD], al
    jmp     .pe_read

.pe_done:
    mov     eax, r13d
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    ret

# ------------------------------------------------------------------------------
# ui_x11_close(state [rdi])
# ------------------------------------------------------------------------------
ui_x11_close:
    mov     eax, dword ptr [rdi + UI_X11_FD]
    test    eax, eax
    js      1f
    push    rdi
    mov     edi, eax
    mov     eax, SYS_CLOSE
    syscall
    pop     rdi
    mov     dword ptr [rdi + UI_X11_FD], -1
1:  ret

# ------------------------------------------------------------------------------
# ui_x11_set_fullscreen(state [rdi], on [esi])
# Sends _NET_WM_STATE ClientMessage (_NET_WM_STATE_FULLSCREEN) to root window.
# ------------------------------------------------------------------------------
ui_x11_set_fullscreen:
    mov     eax, dword ptr [rdi + UI_X11_FD]
    test    eax, eax
    js      .fs_ret
    mov     ecx, dword ptr [rdi + UI_X11_NET_WM_STATE]
    test    ecx, ecx
    jz      .fs_ret
    mov     edx, dword ptr [rdi + UI_X11_NET_FS]
    test    edx, edx
    jz      .fs_ret

    push    rbx
    mov     ebx, eax
    lea     r8, [rip + x11_buf]
    # SendEvent request (opcode 25, len 11 = 44 bytes)
    mov     byte ptr [r8 + 0], 25
    mov     byte ptr [r8 + 1], 0            # propagate = False
    mov     word ptr [r8 + 2], 11
    mov     eax, dword ptr [rdi + UI_X11_ROOT]
    mov     dword ptr [r8 + 4], eax         # destination = root
    mov     dword ptr [r8 + 8], 0x00180000  # SubstructureRedirect | SubstructureNotify
    # Embedded 32-byte ClientMessage event at offset 12
    mov     byte ptr [r8 + 12], 33          # ClientMessage
    mov     byte ptr [r8 + 13], 32          # format = 32
    mov     word ptr [r8 + 14], 0
    mov     eax, dword ptr [rdi + UI_X11_WID]
    mov     dword ptr [r8 + 16], eax        # window
    mov     dword ptr [r8 + 20], ecx        # type = _NET_WM_STATE
    and     esi, 1
    mov     dword ptr [r8 + 24], esi        # data[0]: 0=REMOVE, 1=ADD
    mov     dword ptr [r8 + 28], edx        # data[1]: _NET_WM_STATE_FULLSCREEN
    mov     dword ptr [r8 + 32], 0
    mov     dword ptr [r8 + 36], 1          # source indication: normal app
    mov     dword ptr [r8 + 40], 0
    mov     edi, ebx
    mov     rsi, r8
    mov     edx, 44
    call    x11_write_all
    pop     rbx
.fs_ret:
    ret
