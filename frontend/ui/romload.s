 .intel_syntax noprefix
.include "core/defs.inc"
.include "frontend/ui/ui_defs.inc"

# Transactional cartridge loader. Only an explicitly selected file is
# opened. No directories, collection scans, ROM index or remembered paths.
.bss
.align 8
fstat_buf: .space 144
.text
.global ui_load_rom_file
ui_load_rom_file:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov r12,rdi
    mov r13,rsi
    mov eax,SYS_OPEN
    mov rdi,r13
    xor esi,esi
    xor edx,edx
    syscall
    test rax,rax
    js .lr_err
    mov r14d,eax
    mov eax,SYS_FSTAT
    mov edi,r14d
    lea rsi,[rip+fstat_buf]
    syscall
    test rax,rax
    js .lr_close_err
    mov eax,dword ptr [rip+fstat_buf+24]
    and eax,0xf000
    cmp eax,0x8000
    jne .lr_close_err
    mov rbx,[rip+fstat_buf+48]
    cmp rbx,0x150
    jb .lr_close_err
    mov eax,SYS_MMAP
    xor edi,edi
    mov rsi,rbx
    mov edx,PROT_READ
    mov r10d,MAP_PRIVATE
    mov r8d,r14d
    xor r9d,r9d
    syscall
    test rax,rax
    js .lr_close_err
    mov r15,rax
    mov eax,SYS_CLOSE
    mov edi,r14d
    syscall
    call milogb_create
    test rax,rax
    jz .lr_new_map_err
    mov r14,rax
    mov rdi,r14
    mov rsi,r15
    mov rdx,rbx
    call milogb_load_rom
    test eax,eax
    jnz .lr_new_guest_err
    # Commit only after new cartridge load succeeded.
    mov rdi,r12
    call ui_history_clear
    mov rdi,r12
    call ui_clear_held
    mov rdi,r12
    call ui_audio_reset
    mov byte ptr [r12+UI_AUDIO_STALL],0
    mov rdi,qword ptr [r12+UI_GB]
    call milogb_destroy
    mov rdi,qword ptr [r12+UI_ROM_PTR]
    test rdi,rdi
    jz 1f
    mov rsi,qword ptr [r12+UI_ROM_SIZE]
    mov eax,SYS_MUNMAP
    syscall
1:  mov qword ptr [r12+UI_GB],r14
    mov qword ptr [r12+UI_ROM_PTR],r15
    mov qword ptr [r12+UI_ROM_SIZE],rbx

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

.lr_new_guest_err:
    mov rdi,r14
    call milogb_destroy
.lr_new_map_err:
    mov eax,SYS_MUNMAP
    mov rdi,r15
    mov rsi,rbx
    syscall
    jmp .lr_err
.lr_close_err:
    mov     eax, SYS_CLOSE
    mov     edi, r14d
    syscall
.lr_err:
    mov     eax, -1
.lr_ret:
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    ret
