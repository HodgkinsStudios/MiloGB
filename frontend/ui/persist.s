.intel_syntax noprefix
.include "core/defs.inc"
.include "frontend/ui/ui_defs.inc"

# All persistence is local, bounded, and uses the existing destination
# formats. Replace a file only after a complete write and fsync.
.bss
.align 8
persist_tmp: .space 512
.text
.global ui_write_atomic, ui_read_bounded

# ui_write_atomic(path, bytes, count) -> 0 success, -1 failure.
ui_write_atomic:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov r12,rdi
    mov r13,rsi
    mov r14d,edx
    lea r15,[rip+persist_tmp]
    xor ecx,ecx
.copy:
    cmp ecx,480
    jae .write_fail
    mov al,byte ptr [r12+rcx]
    mov byte ptr [r15+rcx],al
    test al,al
    jz .suffix
    inc ecx
    jmp .copy
.suffix:
    lea rdi,[r15+rcx]
    mov dword ptr [rdi],0x706d742e # .tmp
    mov byte ptr [rdi+4],'.'
    add rdi,5
    push rdi
    mov eax,39                  # getpid
    syscall
    pop rdi
    mov ecx,8
.hex:
    rol eax,4
    mov edx,eax
    and edx,15
    add dl,'0'
    cmp dl,'9'
    jbe 1f
    add dl,7
1:  mov byte ptr [rdi],dl
    inc rdi
    dec ecx
    jnz .hex
    mov byte ptr [rdi],0
    mov eax,SYS_OPEN
    mov rdi,r15
    mov esi,O_WRONLY|O_CREAT|0x80|0x20000  # exclusive, no symlink follow
    mov edx,0600
    syscall
    test rax,rax
    js .write_fail
    mov ebx,eax
.write_loop:
    test r14d,r14d
    jz .sync
    mov eax,SYS_WRITE
    mov edi,ebx
    mov rsi,r13
    mov edx,r14d
    syscall
    cmp rax,-4
    je .write_loop
    test rax,rax
    jle .write_close_fail
    add r13,rax
    sub r14d,eax
    jmp .write_loop
.sync:
    mov eax,74                  # fsync
    mov edi,ebx
    syscall
    cmp rax,-4
    je .sync
    test rax,rax
    js .write_close_fail
    mov eax,SYS_CLOSE
    mov edi,ebx
    syscall
    test rax,rax
    js .write_unlink
    mov eax,82                  # rename
    mov rdi,r15
    mov rsi,r12
    syscall
    test rax,rax
    js .write_unlink
    xor eax,eax
    jmp .write_ret
.write_close_fail:
    mov eax,SYS_CLOSE
    mov edi,ebx
    syscall
.write_unlink:
    mov eax,87                  # unlink only our exclusive temporary file
    mov rdi,r15
    syscall
.write_fail:
    mov eax,-1
.write_ret:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

# ui_read_bounded(path, bytes, capacity) -> byte count, or -1. Caller passes
# one extra byte when checking an exact format to detect trailing content.
ui_read_bounded:
    push rbx
    push r12
    push r13
    push r14
    mov r12,rsi
    mov r13d,edx
    xor r14d,r14d
    mov eax,SYS_OPEN
    xor esi,esi
    xor edx,edx
    syscall
    test rax,rax
    js .read_fail
    mov ebx,eax
.read_loop:
    cmp r14d,r13d
    jae .read_close
    mov eax,SYS_READ
    mov edi,ebx
    lea rsi,[r12+r14]
    mov edx,r13d
    sub edx,r14d
    syscall
    cmp rax,-4
    je .read_loop
    test rax,rax
    js .read_close_fail
    jz .read_close
    add r14d,eax
    jmp .read_loop
.read_close:
    mov eax,SYS_CLOSE
    mov edi,ebx
    syscall
    mov eax,r14d
    jmp .read_ret
.read_close_fail:
    mov eax,SYS_CLOSE
    mov edi,ebx
    syscall
.read_fail:
    mov eax,-1
.read_ret:
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
