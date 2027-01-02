.intel_syntax noprefix
.include "core/defs.inc"
.include "frontend/ui/ui_defs.inc"

# ==============================================================================
# MiloGB UI ROM Browser & Loader (100% Pure x86-64 GAS, Zero Dependencies)
# - Scans directory via raw SYS_GETDENTS64 for .gb / .gbc files
# - Sorts filenames alphabetically in-place
# - Loads selected ROM via open/fstat/mmap into MiloGB core
# ==============================================================================

.bss
.align 8
rom_names_buf:
    .space (UI_MAX_ROMS * UI_ROM_NAME_LEN)
dents_buf:
    .space 16384
sort_tmp:
    .space UI_ROM_NAME_LEN
fstat_buf:
    .space 144

.text
.global ui_romlist_scan
.global ui_romlist_get_name
.global ui_load_rom_file

# Helper: case-insensitive check if NUL-terminated name [rdi] ends in ".gb" or ".gbc"
is_gb_filename:
    push    rbx
    mov     rbx, rdi
    xor     ecx, ecx
1:  cmp     byte ptr [rbx + rcx], 0
    je      2f
    inc     ecx
    jmp     1b
2:  cmp     ecx, 4
    jb      .not_gb
    # Check ".gb" (last 3 chars)
    movzx   eax, byte ptr [rbx + rcx - 3]
    cmp     eax, '.'
    jne     .chk_gbc
    movzx   eax, byte ptr [rbx + rcx - 2]
    or      eax, 0x20
    cmp     eax, 'g'
    jne     .not_gb
    movzx   eax, byte ptr [rbx + rcx - 1]
    or      eax, 0x20
    cmp     eax, 'b'
    jne     .not_gb
    mov     eax, 1
    pop     rbx
    ret
.chk_gbc:
    cmp     ecx, 5
    jb      .not_gb
    movzx   eax, byte ptr [rbx + rcx - 4]
    cmp     eax, '.'
    jne     .not_gb
    movzx   eax, byte ptr [rbx + rcx - 3]
    or      eax, 0x20
    cmp     eax, 'g'
    jne     .not_gb
    movzx   eax, byte ptr [rbx + rcx - 2]
    or      eax, 0x20
    cmp     eax, 'b'
    jne     .not_gb
    movzx   eax, byte ptr [rbx + rcx - 1]
    or      eax, 0x20
    cmp     eax, 'c'
    jne     .not_gb
    mov     eax, 1
    pop     rbx
    ret
.not_gb:
    xor     eax, eax
    pop     rbx
    ret

# Helper: strcmp_ci(a [rdi], b [rsi]) -> eax <0, 0, >0
strcmp_ci:
    xor     ecx, ecx
1:  movzx   eax, byte ptr [rdi + rcx]
    movzx   edx, byte ptr [rsi + rcx]
    cmp     eax, 'A'
    jb      2f
    cmp     eax, 'Z'
    ja      2f
    add     eax, 32
2:  cmp     edx, 'A'
    jb      3f
    cmp     edx, 'Z'
    ja      3f
    add     edx, 32
3:  sub     eax, edx
    jnz     4f
    cmp     byte ptr [rdi + rcx], 0
    je      4f
    inc     ecx
    jmp     1b
4:  ret

# ------------------------------------------------------------------------------
# ui_romlist_scan(state [rdi], dir_path [rsi]) -> eax = count
# ------------------------------------------------------------------------------
ui_romlist_scan:
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15
    mov     r12, rdi               # state
    mov     dword ptr [r12 + UI_ROM_COUNT], 0
    mov     dword ptr [r12 + UI_ROM_SEL], 0
    mov     dword ptr [r12 + UI_ROM_SCROLL], 0

    # Copy dir_path into UI_DIR_PATH
    lea     rdi, [r12 + UI_DIR_PATH]
    xor     ecx, ecx
.cp_dir:
    mov     al, [rsi + rcx]
    mov     [rdi + rcx], al
    test    al, al
    jz      .cp_dir_done
    inc     ecx
    cmp     ecx, 250
    jb      .cp_dir
    mov     byte ptr [rdi + rcx], 0
.cp_dir_done:

    # open(dir_path, O_RDONLY | O_DIRECTORY, 0)
    mov     eax, SYS_OPEN
    lea     rdi, [r12 + UI_DIR_PATH]
    mov     esi, O_RDONLY | O_DIRECTORY
    xor     edx, edx
    syscall
    cmp     rax, -4096
    ja      .scan_done
    mov     r13d, eax              # dir fd
    xor     r14d, r14d             # count

.read_dents:
    mov     eax, SYS_GETDENTS64
    mov     edi, r13d
    lea     rsi, [rip + dents_buf]
    mov     edx, 16384
    syscall
    cmp     rax, 0
    jle     .close_dir
    mov     r15, rax               # bytes read
    xor     rbx, rbx               # offset in dents_buf
.next_ent:
    cmp     rbx, r15
    jae     .read_dents
    cmp     r14d, UI_MAX_ROMS
    jae     .close_dir
    lea     rsi, [rip + dents_buf]
    add     rsi, rbx
    movzx   ecx, word ptr [rsi + 16]   # d_reclen
    add     rbx, rcx
    lea     rdi, [rsi + 19]            # d_name
    call    is_gb_filename
    test    eax, eax
    jz      .next_ent
    # Copy filename to rom_names_buf[r14d]
    mov     eax, r14d
    imul    eax, UI_ROM_NAME_LEN
    lea     rdx, [rip + rom_names_buf]
    add     rdx, rax
    xor     ecx, ecx
.cp_name:
    mov     al, [rdi + rcx]
    mov     [rdx + rcx], al
    test    al, al
    jz      .cp_name_done
    inc     ecx
    cmp     ecx, UI_ROM_NAME_LEN - 1
    jb      .cp_name
    mov     byte ptr [rdx + rcx], 0
.cp_name_done:
    inc     r14d
    jmp     .next_ent

.close_dir:
    mov     eax, SYS_CLOSE
    mov     edi, r13d
    syscall
    mov     [r12 + UI_ROM_COUNT], r14d

    # Simple selection sort (n <= 512)
    cmp     r14d, 2
    jb      .scan_done
    xor     ebx, ebx               # i
.s_i:
    lea     eax, [ebx + 1]
    cmp     eax, r14d
    jae     .scan_done
    mov     r15d, eax              # j
.s_j:
    cmp     r15d, r14d
    jae     .s_next_i
    mov     eax, ebx
    imul    eax, UI_ROM_NAME_LEN
    lea     rdi, [rip + rom_names_buf]
    add     rdi, rax
    mov     eax, r15d
    imul    eax, UI_ROM_NAME_LEN
    lea     rsi, [rip + rom_names_buf]
    add     rsi, rax
    call    strcmp_ci
    cmp     eax, 0
    jle     .s_no_swap
    # swap entries [ebx] and [r15d]
    push    rdi
    push    rsi
    lea     rax, [rip + sort_tmp]
    mov     rcx, UI_ROM_NAME_LEN / 8
    mov     r8, rdi
    mov     r9, rax
.sw1:
    mov     r10, [r8]
    mov     [r9], r10
    add     r8, 8
    add     r9, 8
    dec     rcx
    jnz     .sw1
    mov     rcx, UI_ROM_NAME_LEN / 8
    mov     r8, rsi
    mov     r9, rdi
.sw2:
    mov     r10, [r8]
    mov     [r9], r10
    add     r8, 8
    add     r9, 8
    dec     rcx
    jnz     .sw2
    mov     rcx, UI_ROM_NAME_LEN / 8
    lea     r8, [rip + sort_tmp]
    mov     r9, rsi
.sw3:
    mov     r10, [r8]
    mov     [r9], r10
    add     r8, 8
    add     r9, 8
    dec     rcx
    jnz     .sw3
    pop     rsi
    pop     rdi
.s_no_swap:
    inc     r15d
    jmp     .s_j
.s_next_i:
    inc     ebx
    jmp     .s_i

.scan_done:
    mov     eax, [r12 + UI_ROM_COUNT]
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    ret

# ------------------------------------------------------------------------------
# ui_romlist_get_name(idx [eax]) -> rax = ptr to NUL-terminated filename
# ------------------------------------------------------------------------------
ui_romlist_get_name:
    imul    eax, UI_ROM_NAME_LEN
    lea     rcx, [rip + rom_names_buf]
    lea     rax, [rcx + rax]
    ret

# ------------------------------------------------------------------------------
# ui_load_rom_file(state [rdi], path [rsi]) -> eax=0 ok, -1 err
# Unmaps any previous ROM, opens+mmaps new ROM, calls milogb_load_rom.
# ------------------------------------------------------------------------------
ui_load_rom_file:
    push    rbx
    push    r12
    push    r13
    push    r14
    mov     r12, rdi               # state
    mov     r13, rsi               # path
    call    ui_audio_reset

    # Unmap previous ROM if mapped
    mov     rax, [r12 + UI_ROM_PTR]
    test    rax, rax
    jz      1f
    mov     rdi, rax
    mov     rsi, [r12 + UI_ROM_SIZE]
    mov     eax, SYS_MUNMAP
    syscall
    mov     qword ptr [r12 + UI_ROM_PTR], 0
    mov     qword ptr [r12 + UI_ROM_SIZE], 0
1:
    # open(path, O_RDONLY, 0)
    mov     eax, SYS_OPEN
    mov     rdi, r13
    xor     esi, esi
    xor     edx, edx
    syscall
    cmp     rax, -4096
    ja      .lr_err
    mov     r14d, eax              # fd

    # fstat(fd, fstat_buf)
    mov     eax, SYS_FSTAT
    mov     edi, r14d
    lea     rsi, [rip + fstat_buf]
    syscall
    cmp     rax, -4096
    ja      .lr_close_err
    mov     rbx, [rip + fstat_buf + 48]   # st_size
    cmp     rbx, 0x150
    jb      .lr_close_err

    # mmap(NULL, size, PROT_READ, MAP_PRIVATE, fd, 0)
    mov     eax, SYS_MMAP
    xor     edi, edi
    mov     rsi, rbx
    mov     edx, PROT_READ
    mov     r10d, MAP_PRIVATE
    mov     r8d, r14d
    xor     r9d, r9d
    syscall
    cmp     rax, -4096
    ja      .lr_close_err
    mov     [r12 + UI_ROM_PTR], rax
    mov     [r12 + UI_ROM_SIZE], rbx

    # close fd (mapping remains valid)
    mov     eax, SYS_CLOSE
    mov     edi, r14d
    syscall

    # milogb_load_rom(gb, ptr, size)
    mov     rdi, [r12 + UI_GB]
    mov     rsi, [r12 + UI_ROM_PTR]
    mov     rdx, [r12 + UI_ROM_SIZE]
    call    milogb_load_rom
    test    eax, eax
    jnz     .lr_err

    # Extract basename into UI_CUR_ROM_NAME
    mov     rsi, r13
    mov     r8, r13
.bn_scan:
    mov     al, [rsi]
    test    al, al
    jz      .bn_copy
    cmp     al, '/'
    jne     2f
    lea     r8, [rsi + 1]
2:  inc     rsi
    jmp     .bn_scan
.bn_copy:
    lea     rdi, [r12 + UI_CUR_ROM_NAME]
    xor     ecx, ecx
3:  mov     al, [r8 + rcx]
    mov     [rdi + rcx], al
    test    al, al
    jz      4f
    inc     ecx
    cmp     ecx, UI_ROM_NAME_LEN - 1
    jb      3b
    mov     byte ptr [rdi + rcx], 0
4:  xor     eax, eax
    jmp     .lr_ret

.lr_close_err:
    mov     eax, SYS_CLOSE
    mov     edi, r14d
    syscall
.lr_err:
    mov     eax, -1
.lr_ret:
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    ret
