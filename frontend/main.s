.intel_syntax noprefix
.include "core/defs.inc"

.section .rodata
usage_msg:
    .ascii "MiloGB CLI v0.1.2\n"
    .ascii "Usage:\n"
    .ascii "  milogb --cli [options] <rom.gb>\n"
    .ascii "Options:\n"
    .ascii "  -h, --help             Show this help message\n"
    .ascii "  -v, --version          Show MiloGB core version\n"
    .ascii "  -f, --frames <N>       Run N frames (default: 1)\n"
    .ascii "  -i, --info             Print ROM header info only\n"
    .ascii "  -d, --dump-fb <out>    Write 160x144 P5 PGM grayscale frame\n"
    .ascii "  -w, --dump-wav <out>   Write 44.1kHz 16-bit mono RIFF/WAVE audio\n"
    .ascii "  -k, --keys <hex>       Set active-low joypad byte (default: FF)\n"
usage_len = . - usage_msg

err_open_msg:   .ascii "Error: could not open ROM file\n"
err_open_len = . - err_open_msg
err_small_msg:  .ascii "Error: ROM file is smaller than 0x150 bytes\n"
err_small_len = . - err_small_msg
err_core_msg:   .ascii "Error: failed to initialize MiloGB core\n"
err_core_len = . - err_core_msg
err_dump_msg:   .ascii "Error: could not write output file\n"
err_dump_len = . - err_dump_msg

pgm_hdr:        .ascii "P5\n160 144\n255\n"
pgm_hdr_len = . - pgm_hdr
shade_to_gray:  .byte 255, 170, 85, 0

lbl_title:      .ascii "ROM Title  : "
lbl_title_len = . - lbl_title
lbl_size:       .ascii "ROM Size   : 0x"
lbl_size_len = . - lbl_size
lbl_mbc:        .ascii "Cart Type  : 0x"
lbl_mbc_len = . - lbl_mbc
lbl_frames:     .ascii "Frames Run : "
lbl_frames_len = . - lbl_frames
lbl_pc:         .ascii "PC=0x"
lbl_pc_len = . - lbl_pc
lbl_sp:         .ascii " SP=0x"
lbl_sp_len = . - lbl_sp
lbl_af:         .ascii " AF=0x"
lbl_af_len = . - lbl_af
lbl_bc:         .ascii " BC=0x"
lbl_bc_len = . - lbl_bc
lbl_de:         .ascii " DE=0x"
lbl_de_len = . - lbl_de
lbl_hl:         .ascii " HL=0x"
lbl_hl_len = . - lbl_hl
lbl_ly:         .ascii " LY=0x"
lbl_ly_len = . - lbl_ly
lbl_cyc:        .ascii "Cycles     : "
lbl_cyc_len = . - lbl_cyc
lbl_unimpl:     .ascii "Unimpl Ops : "
lbl_unimpl_len = . - lbl_unimpl
lbl_lastop:     .ascii "Last Op    : 0x"
lbl_lastop_len = . - lbl_lastop
lbl_dumped:     .ascii "PGM Dump   : "
lbl_dumped_len = . - lbl_dumped
lbl_wav:        .ascii "WAV Dump   : "
lbl_wav_len = . - lbl_wav
newline:        .ascii "\n"
hex_digits:     .ascii "0123456789ABCDEF"

opt_help_s:     .asciz "-h"
opt_help_l:     .asciz "--help"
opt_ver_s:      .asciz "-v"
opt_ver_l:      .asciz "--version"
opt_info_s:     .asciz "-i"
opt_info_l:     .asciz "--info"
opt_frames_s:   .asciz "-f"
opt_frames_l:   .asciz "--frames"
opt_dump_s:     .asciz "-d"
opt_dump_l:     .asciz "--dump-fb"
opt_wav_s:      .asciz "-w"
opt_wav_l:      .asciz "--dump-wav"
opt_keys_s:     .asciz "-k"
opt_keys_l:     .asciz "--keys"

.section .bss
stat_buf:       .space 144
cpu_snap:       .space 32
num_buf:        .space 32
pgm_pixels:     .space DMG_FB_SIZE
wav_hdr:        .space 44
wav_samples:    .space (DMG_AUDIO_MAX_SAMPLES * 2)
dump_path_ptr:  .space 8
wav_path_ptr:   .space 8
wav_fd:         .space 8
wav_total_bytes: .space 8
joypad_mask:    .space 1

.text
.global cli_entry

.extern milogb_get_version
.extern milogb_create
.extern milogb_destroy
.extern milogb_load_rom
.extern milogb_run_frame
.extern milogb_get_framebuffer
.extern milogb_get_audio_samples
.extern milogb_set_joypad
.extern milogb_get_cpu_state

write_all:
    mov     eax, SYS_WRITE
    syscall
    ret

strlen:
    xor     eax, eax
1:
    cmp     byte ptr [rdi + rax], 0
    je      2f
    inc     rax
    jmp     1b
2:
    ret

streq:
1:
    mov     al, [rdi]
    mov     cl, [rsi]
    cmp     al, cl
    jne     .neq
    test    al, al
    jz      .eq
    inc     rdi
    inc     rsi
    jmp     1b
.eq:
    mov     eax, 1
    ret
.neq:
    xor     eax, eax
    ret

parse_u64:
    xor     eax, eax
1:
    movzx   ecx, byte ptr [rdi]
    sub     ecx, '0'
    cmp     ecx, 9
    ja      2f
    imul    rax, rax, 10
    add     rax, rcx
    inc     rdi
    jmp     1b
2:
    ret

parse_hex_u8:
    # rdi = optional "0x" + hex digits -> al
    xor     eax, eax
    cmp     byte ptr [rdi], '0'
    jne     1f
    cmp     byte ptr [rdi + 1], 'x'
    je      .skip2
    cmp     byte ptr [rdi + 1], 'X'
    jne     1f
.skip2:
    add     rdi, 2
1:
    movzx   ecx, byte ptr [rdi]
    test    ecx, ecx
    jz      .ph_done
    cmp     ecx, '0'
    jb      .ph_done
    cmp     ecx, '9'
    jbe     .ph_dig
    or      ecx, 0x20
    cmp     ecx, 'a'
    jb      .ph_done
    cmp     ecx, 'f'
    ja      .ph_done
    sub     ecx, 'a' - 10
    jmp     .ph_add
.ph_dig:
    sub     ecx, '0'
.ph_add:
    shl     eax, 4
    or      eax, ecx
    inc     rdi
    jmp     1b
.ph_done:
    ret

print_cstr:
    push    rdi
    call    strlen
    mov     rdx, rax
    pop     rsi
    mov     edi, STDOUT
    call    write_all
    ret

print_hex_byte:
    movzx   eax, dil
    lea     r8, [rip + hex_digits]
    lea     rsi, [rip + num_buf]
    mov     ecx, eax
    shr     ecx, 4
    mov     cl, [r8 + rcx]
    mov     [rsi], cl
    and     eax, 0x0F
    mov     al, [r8 + rax]
    mov     [rsi + 1], al
    mov     edi, STDOUT
    mov     edx, 2
    call    write_all
    ret

print_hex_word:
    push    rdi
    shr     edi, 8
    call    print_hex_byte
    pop     rdi
    call    print_hex_byte
    ret

print_hex_u64:
    lea     r8, [rip + hex_digits]
    lea     rsi, [rip + num_buf + 16]
    mov     rcx, rdi
    xor     r9d, r9d
    test    rcx, rcx
    jnz     1f
    dec     rsi
    mov     byte ptr [rsi], '0'
    mov     r9d, 1
    jmp     2f
1:
    test    rcx, rcx
    jz      2f
    mov     eax, ecx
    and     eax, 0x0F
    mov     al, [r8 + rax]
    dec     rsi
    mov     [rsi], al
    inc     r9d
    shr     rcx, 4
    jmp     1b
2:
    mov     edi, STDOUT
    mov     edx, r9d
    call    write_all
    ret

print_dec_u64:
    mov     rax, rdi
    lea     rsi, [rip + num_buf + 24]
    xor     r9d, r9d
    mov     r10d, 10
    test    rax, rax
    jnz     1f
    dec     rsi
    mov     byte ptr [rsi], '0'
    mov     r9d, 1
    jmp     2f
1:
    test    rax, rax
    jz      2f
    xor     edx, edx
    div     r10
    add     dl, '0'
    dec     rsi
    mov     [rsi], dl
    inc     r9d
    jmp     1b
2:
    mov     edi, STDOUT
    mov     edx, r9d
    call    write_all
    ret

print_nl:
    mov     edi, STDOUT
    lea     rsi, [rip + newline]
    mov     edx, 1
    call    write_all
    ret

write_wav_header:
    # rdi = fd, esi = data_bytes
    lea     rax, [rip + wav_hdr]
    mov     dword ptr [rax + 0],  0x46464952  # "RIFF"
    lea     ecx, [esi + 36]
    mov     dword ptr [rax + 4],  ecx         # ChunkSize
    mov     dword ptr [rax + 8],  0x45564157  # "WAVE"
    mov     dword ptr [rax + 12], 0x20746D66  # "fmt "
    mov     dword ptr [rax + 16], 16          # Subchunk1Size
    mov     word  ptr [rax + 20], 1           # PCM
    mov     word  ptr [rax + 22], 1           # Mono
    mov     dword ptr [rax + 24], 44100       # SampleRate
    mov     dword ptr [rax + 28], 88200       # ByteRate (44100 * 2)
    mov     word  ptr [rax + 32], 2           # BlockAlign
    mov     word  ptr [rax + 34], 16          # BitsPerSample
    mov     dword ptr [rax + 36], 0x61746164  # "data"
    mov     dword ptr [rax + 40], esi         # Subchunk2Size
    mov     rsi, rax
    mov     edx, 44
    call    write_all
    ret

cli_entry:
    mov     r12, [rsp]
    lea     r13, [rsp + 8]
    and     rsp, -16

    cmp     r12, 2
    jl      .show_usage

    xor     r14, r14
    mov     r15, 1
    xor     ebx, ebx
    lea     rax, [rip + dump_path_ptr]
    mov     qword ptr [rax], 0
    lea     rax, [rip + wav_path_ptr]
    mov     qword ptr [rax], 0
    lea     rax, [rip + joypad_mask]
    mov     byte ptr [rax], 0xFF
    mov     rbp, 1

.parse_args:
    cmp     rbp, r12
    jge     .args_done
    mov     rdi, [r13 + rbp * 8]

    push    rdi
    lea     rsi, [rip + opt_help_s]
    call    streq
    pop     rdi
    test    eax, eax
    jnz     .show_usage
    push    rdi
    lea     rsi, [rip + opt_help_l]
    call    streq
    pop     rdi
    test    eax, eax
    jnz     .show_usage

    push    rdi
    lea     rsi, [rip + opt_ver_s]
    call    streq
    pop     rdi
    test    eax, eax
    jnz     .show_version
    push    rdi
    lea     rsi, [rip + opt_ver_l]
    call    streq
    pop     rdi
    test    eax, eax
    jnz     .show_version

    push    rdi
    lea     rsi, [rip + opt_info_s]
    call    streq
    pop     rdi
    test    eax, eax
    jnz     .set_info
    push    rdi
    lea     rsi, [rip + opt_info_l]
    call    streq
    pop     rdi
    test    eax, eax
    jnz     .set_info

    push    rdi
    lea     rsi, [rip + opt_frames_s]
    call    streq
    pop     rdi
    test    eax, eax
    jnz     .read_frames
    push    rdi
    lea     rsi, [rip + opt_frames_l]
    call    streq
    pop     rdi
    test    eax, eax
    jnz     .read_frames

    push    rdi
    lea     rsi, [rip + opt_dump_s]
    call    streq
    pop     rdi
    test    eax, eax
    jnz     .read_dump
    push    rdi
    lea     rsi, [rip + opt_dump_l]
    call    streq
    pop     rdi
    test    eax, eax
    jnz     .read_dump

    push    rdi
    lea     rsi, [rip + opt_wav_s]
    call    streq
    pop     rdi
    test    eax, eax
    jnz     .read_wav
    push    rdi
    lea     rsi, [rip + opt_wav_l]
    call    streq
    pop     rdi
    test    eax, eax
    jnz     .read_wav

    push    rdi
    lea     rsi, [rip + opt_keys_s]
    call    streq
    pop     rdi
    test    eax, eax
    jnz     .read_keys
    push    rdi
    lea     rsi, [rip + opt_keys_l]
    call    streq
    pop     rdi
    test    eax, eax
    jnz     .read_keys

    mov     r14, rdi
    jmp     .next_arg

.set_info:
    mov     ebx, 1
    jmp     .next_arg

.read_frames:
    inc     rbp
    cmp     rbp, r12
    jge     .show_usage
    mov     rdi, [r13 + rbp * 8]
    call    parse_u64
    mov     r15, rax
    jmp     .next_arg

.read_dump:
    inc     rbp
    cmp     rbp, r12
    jge     .show_usage
    mov     rax, [r13 + rbp * 8]
    lea     rcx, [rip + dump_path_ptr]
    mov     [rcx], rax
    jmp     .next_arg

.read_wav:
    inc     rbp
    cmp     rbp, r12
    jge     .show_usage
    mov     rax, [r13 + rbp * 8]
    lea     rcx, [rip + wav_path_ptr]
    mov     [rcx], rax
    jmp     .next_arg

.read_keys:
    inc     rbp
    cmp     rbp, r12
    jge     .show_usage
    mov     rdi, [r13 + rbp * 8]
    call    parse_hex_u8
    lea     rcx, [rip + joypad_mask]
    mov     [rcx], al

.next_arg:
    inc     rbp
    jmp     .parse_args

.args_done:
    test    r14, r14
    jz      .show_usage

    mov     eax, SYS_OPEN
    mov     rdi, r14
    xor     esi, esi
    xor     edx, edx
    syscall
    test    rax, rax
    js      .err_open
    mov     r12, rax

    mov     eax, SYS_FSTAT
    mov     rdi, r12
    lea     rsi, [rip + stat_buf]
    syscall
    test    rax, rax
    js      .err_open
    lea     rax, [rip + stat_buf]
    mov     r13, [rax + 48]
    cmp     r13, 0x150
    jb      .err_small

    mov     eax, SYS_MMAP
    xor     edi, edi
    mov     rsi, r13
    mov     edx, PROT_READ
    mov     r10d, MAP_PRIVATE
    mov     r8, r12
    xor     r9d, r9d
    syscall
    cmp     rax, -4096
    ja      .err_open
    mov     rbp, rax

    mov     eax, SYS_CLOSE
    mov     rdi, r12
    syscall

    # Header output
    mov     edi, STDOUT
    lea     rsi, [rip + lbl_title]
    mov     edx, lbl_title_len
    call    write_all
    xor     ecx, ecx
.title_loop:
    cmp     ecx, 16
    jge     .title_end
    movzx   eax, byte ptr [rbp + 0x0134 + rcx]
    test    al, al
    jz      .title_end
    cmp     al, 32
    jb      .title_next
    cmp     al, 126
    ja      .title_next
    lea     rsi, [rip + num_buf]
    mov     [rsi], al
    push    rcx
    mov     edi, STDOUT
    mov     edx, 1
    call    write_all
    pop     rcx
.title_next:
    inc     ecx
    jmp     .title_loop
.title_end:
    call    print_nl

    mov     edi, STDOUT
    lea     rsi, [rip + lbl_size]
    mov     edx, lbl_size_len
    call    write_all
    mov     rdi, r13
    call    print_hex_u64
    call    print_nl

    mov     edi, STDOUT
    lea     rsi, [rip + lbl_mbc]
    mov     edx, lbl_mbc_len
    call    write_all
    movzx   edi, byte ptr [rbp + 0x0147]
    call    print_hex_byte
    call    print_nl

    test    ebx, ebx
    jnz     .exit_ok_unmap

    call    milogb_create
    test    rax, rax
    jz      .err_core
    mov     r12, rax

    mov     rdi, r12
    mov     rsi, rbp
    mov     rdx, r13
    call    milogb_load_rom
    test    eax, eax
    jnz     .err_small

    # Apply joypad mask
    mov     rdi, r12
    lea     rax, [rip + joypad_mask]
    movzx   esi, byte ptr [rax]
    call    milogb_set_joypad

    # Optional WAV file open + placeholder header
    lea     rax, [rip + wav_fd]
    mov     qword ptr [rax], -1
    lea     rax, [rip + wav_total_bytes]
    mov     qword ptr [rax], 0
    lea     rax, [rip + wav_path_ptr]
    mov     rdi, [rax]
    test    rdi, rdi
    jz      .no_wav_open
    mov     eax, SYS_OPEN
    mov     esi, O_WRONLY | O_CREAT | O_TRUNC
    mov     edx, FILE_MODE_644
    syscall
    test    rax, rax
    js      .err_dump
    lea     rcx, [rip + wav_fd]
    mov     [rcx], rax
    mov     rdi, rax
    xor     esi, esi
    call    write_wav_header
.no_wav_open:

    # Run frames (and drain audio each frame if WAV output active)
    xor     rbx, rbx
.run_frames:
    cmp     rbx, r15
    jge     .frames_done
    mov     rdi, r12
    call    milogb_run_frame

    lea     rax, [rip + wav_fd]
    mov     rax, [rax]
    test    rax, rax
    js      .no_frame_audio
    mov     rdi, r12
    lea     rsi, [rip + wav_samples]
    mov     edx, DMG_AUDIO_MAX_SAMPLES
    call    milogb_get_audio_samples
    test    eax, eax
    jz      .no_frame_audio
    shl     eax, 1                   # samples * 2 bytes
    push    rax
    lea     rcx, [rip + wav_total_bytes]
    add     [rcx], rax
    lea     rcx, [rip + wav_fd]
    mov     rdi, [rcx]
    lea     rsi, [rip + wav_samples]
    pop     rdx
    call    write_all
.no_frame_audio:
    inc     rbx
    jmp     .run_frames
.frames_done:

    # Check Blargg cartridge RAM text output (0xA001..0xA003 == DE B0 61)
    mov     rdi, r12
    mov     esi, 0xA001
    call    milogb_get_memory_byte
    cmp     al, 0xDE
    jne     .no_blargg_ram
    mov     rdi, r12
    mov     esi, 0xA002
    call    milogb_get_memory_byte
    cmp     al, 0xB0
    jne     .no_blargg_ram
    mov     rdi, r12
    mov     esi, 0xA003
    call    milogb_get_memory_byte
    cmp     al, 0x61
    jne     .no_blargg_ram
    mov     ebx, 0xA004
.blargg_ram_loop:
    cmp     ebx, 0xC000
    jae     .blargg_ram_end
    mov     rdi, r12
    mov     esi, ebx
    call    milogb_get_memory_byte
    test    al, al
    jz      .blargg_ram_end
    lea     rsi, [rip + num_buf]
    mov     [rsi], al
    mov     edi, STDOUT
    mov     edx, 1
    call    write_all
    inc     ebx
    jmp     .blargg_ram_loop
.blargg_ram_end:
    call    print_nl
.no_blargg_ram:

    # Finalize WAV header with lseek(fd, 0, SEEK_SET)
    lea     rax, [rip + wav_fd]
    mov     rbx, [rax]
    test    rbx, rbx
    js      .skip_wav_close
    mov     eax, 8                   # SYS_LSEEK
    mov     rdi, rbx
    xor     esi, esi
    xor     edx, edx
    syscall
    mov     rdi, rbx
    lea     rax, [rip + wav_total_bytes]
    mov     esi, [rax]
    call    write_wav_header
    mov     eax, SYS_CLOSE
    mov     rdi, rbx
    syscall

    mov     edi, STDOUT
    lea     rsi, [rip + lbl_wav]
    mov     edx, lbl_wav_len
    call    write_all
    lea     rax, [rip + wav_path_ptr]
    mov     rdi, [rax]
    call    print_cstr
    call    print_nl
.skip_wav_close:

    # Optional PGM dump
    lea     rax, [rip + dump_path_ptr]
    mov     rax, [rax]
    test    rax, rax
    jz      .skip_dump
    push    rax
    mov     rdi, r12
    call    milogb_get_framebuffer
    mov     rsi, rax
    lea     rdi, [rip + pgm_pixels]
    lea     r8, [rip + shade_to_gray]
    xor     ecx, ecx
.conv_loop:
    movzx   eax, byte ptr [rsi + rcx]
    and     eax, 3
    mov     al, [r8 + rax]
    mov     [rdi + rcx], al
    inc     ecx
    cmp     ecx, DMG_FB_SIZE
    jb      .conv_loop
    pop     rdi
    mov     eax, SYS_OPEN
    mov     esi, O_WRONLY | O_CREAT | O_TRUNC
    mov     edx, FILE_MODE_644
    syscall
    test    rax, rax
    js      .err_dump
    mov     rbx, rax
    mov     rdi, rbx
    lea     rsi, [rip + pgm_hdr]
    mov     edx, pgm_hdr_len
    call    write_all
    mov     rdi, rbx
    lea     rsi, [rip + pgm_pixels]
    mov     edx, DMG_FB_SIZE
    call    write_all
    mov     eax, SYS_CLOSE
    mov     rdi, rbx
    syscall

    mov     edi, STDOUT
    lea     rsi, [rip + lbl_dumped]
    mov     edx, lbl_dumped_len
    call    write_all
    lea     rax, [rip + dump_path_ptr]
    mov     rdi, [rax]
    call    print_cstr
    call    print_nl
.skip_dump:

    # Print CPU state summary
    mov     edi, STDOUT
    lea     rsi, [rip + lbl_frames]
    mov     edx, lbl_frames_len
    call    write_all
    mov     rdi, r15
    call    print_dec_u64
    call    print_nl

    mov     rdi, r12
    lea     rsi, [rip + cpu_snap]
    call    milogb_get_cpu_state
    lea     rbx, [rip + cpu_snap]

    mov     edi, STDOUT
    lea     rsi, [rip + lbl_pc]
    mov     edx, lbl_pc_len
    call    write_all
    movzx   edi, word ptr [rbx + SNAP_PC]
    call    print_hex_word

    mov     edi, STDOUT
    lea     rsi, [rip + lbl_sp]
    mov     edx, lbl_sp_len
    call    write_all
    movzx   edi, word ptr [rbx + SNAP_SP]
    call    print_hex_word

    mov     edi, STDOUT
    lea     rsi, [rip + lbl_af]
    mov     edx, lbl_af_len
    call    write_all
    movzx   edi, byte ptr [rbx + SNAP_A]
    shl     edi, 8
    or      dil, byte ptr [rbx + SNAP_F]
    call    print_hex_word

    mov     edi, STDOUT
    lea     rsi, [rip + lbl_bc]
    mov     edx, lbl_bc_len
    call    write_all
    movzx   edi, byte ptr [rbx + SNAP_B]
    shl     edi, 8
    or      dil, byte ptr [rbx + SNAP_C]
    call    print_hex_word

    mov     edi, STDOUT
    lea     rsi, [rip + lbl_de]
    mov     edx, lbl_de_len
    call    write_all
    movzx   edi, byte ptr [rbx + SNAP_D]
    shl     edi, 8
    or      dil, byte ptr [rbx + SNAP_E]
    call    print_hex_word

    mov     edi, STDOUT
    lea     rsi, [rip + lbl_hl]
    mov     edx, lbl_hl_len
    call    write_all
    movzx   edi, byte ptr [rbx + SNAP_H]
    shl     edi, 8
    or      dil, byte ptr [rbx + SNAP_L]
    call    print_hex_word

    mov     edi, STDOUT
    lea     rsi, [rip + lbl_ly]
    mov     edx, lbl_ly_len
    call    write_all
    movzx   edi, byte ptr [rbx + SNAP_LY]
    call    print_hex_byte
    call    print_nl

    mov     edi, STDOUT
    lea     rsi, [rip + lbl_cyc]
    mov     edx, lbl_cyc_len
    call    write_all
    mov     rdi, [rbx + SNAP_CYCLES]
    call    print_dec_u64
    call    print_nl

    mov     edi, STDOUT
    lea     rsi, [rip + lbl_unimpl]
    mov     edx, lbl_unimpl_len
    call    write_all
    mov     rdi, [rbx + SNAP_UNIMPL]
    call    print_dec_u64
    call    print_nl

    mov     edi, STDOUT
    lea     rsi, [rip + lbl_lastop]
    mov     edx, lbl_lastop_len
    call    write_all
    movzx   edi, byte ptr [rbx + SNAP_LASTOP]
    call    print_hex_byte
    call    print_nl

    mov     rdi, r12
    call    milogb_destroy
.exit_ok_unmap:
    mov     eax, SYS_MUNMAP
    mov     rdi, rbp
    mov     rsi, r13
    syscall
    xor     edi, edi
    jmp     .exit

.show_version:
    call    milogb_get_version
    mov     rdi, rax
    call    print_cstr
    call    print_nl
    xor     edi, edi
    jmp     .exit

.show_usage:
    mov     edi, STDOUT
    lea     rsi, [rip + usage_msg]
    mov     edx, usage_len
    call    write_all
    xor     edi, edi
    jmp     .exit

.err_open:
    mov     edi, STDERR
    lea     rsi, [rip + err_open_msg]
    mov     edx, err_open_len
    call    write_all
    mov     edi, 1
    jmp     .exit

.err_small:
    mov     edi, STDERR
    lea     rsi, [rip + err_small_msg]
    mov     edx, err_small_len
    call    write_all
    mov     edi, 1
    jmp     .exit

.err_core:
    mov     edi, STDERR
    lea     rsi, [rip + err_core_msg]
    mov     edx, err_core_len
    call    write_all
    mov     edi, 1
    jmp     .exit

.err_dump:
    mov     edi, STDERR
    lea     rsi, [rip + err_dump_msg]
    mov     edx, err_dump_len
    call    write_all
    mov     edi, 1

.exit:
    mov     eax, SYS_EXIT
    syscall
