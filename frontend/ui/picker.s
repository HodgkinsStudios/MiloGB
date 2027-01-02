.intel_syntax noprefix
.include "core/defs.inc"
.include "frontend/ui/ui_defs.inc"

.section .rodata
zenity: .asciz "/usr/bin/zenity"
kdialog: .asciz "/usr/bin/kdialog"
zen_select: .asciz "--file-selection"
zen_title: .asciz "--title=Open Game Boy ROM"
zen_filename: .asciz "--filename="
# Enumerate all suffix case variants; native choosers need not implement bracket globs.
zen_filter: .asciz "--file-filter=Game Boy ROMs | *.gb *.gB *.Gb *.GB *.gbc *.gbC *.gBc *.gBC *.Gbc *.GbC *.GBc *.GBC"
kd_select: .asciz "--getopenfilename"
kd_title_opt: .asciz "--title"
kd_title: .asciz "Open Game Boy ROM"
kd_filter: .asciz "*.gb *.gB *.Gb *.GB *.gbc *.gbC *.gBc *.gBC *.Gbc *.GbC *.GBc *.GBC|Game Boy ROMs"
downloads: .asciz "/Downloads"
dot_dir: .asciz "."

.bss
.align 8
picker_dir: .space 256
picker_arg: .space 280
picker_argv: .space 64
picker_path: .space 513
picker_spill: .space 256
picker_pipe: .space 8
picker_status: .long 0

.text
.global ui_picker_open,ui_picker_default_dir

# Choose Downloads if it exists, HOME otherwise, then the current directory.
# Return a stable NUL-terminated local string.
ui_picker_default_dir:
    push rbx
    mov rbx,rdi
    lea rsi,[rbx+UI_HOME_ENV]
    lea rdi,[rip+picker_dir]
    xor ecx,ecx
.cp_home:
    cmp ecx,127
    jae .home_done
    mov al,byte ptr [rsi+rcx]
    mov byte ptr [rdi+rcx],al
    test al,al
    jz .home_done
    inc ecx
    jmp .cp_home
.home_done:
    test ecx,ecx
    jz .dir_dot
    mov byte ptr [rdi+rcx],0
    push rcx
    lea rdi,[rdi+rcx]
    lea rsi,[rip+downloads]
    mov ecx,11
    rep movsb
    lea rdi,[rip+picker_dir]
    call .dir_test
    pop rcx
    test eax,eax
    jz .dir_done
    lea rdi,[rip+picker_dir]
    mov byte ptr [rdi+rcx],0
    call .dir_test
    test eax,eax
    jz .dir_done
.dir_dot:
    lea rdi,[rip+picker_dir]
    mov word ptr [rdi],'.'
.dir_done:
    lea rax,[rip+picker_dir]
    pop rbx
    ret
.dir_test:
    mov eax,SYS_OPEN
    mov esi,O_DIRECTORY
    xor edx,edx
    syscall
    test eax,eax
    js 1f
    mov edi,eax
    mov eax,SYS_CLOSE
    syscall
    xor eax,eax
1:  ret

# ui_picker_open(state) -> eax: 1 selected (path in UI_PATH_BUF);
# 0 cancelled; -1 chooser absent (use manual path entry); -2 actual error.
# Uses direct execve, not a shell, and accepts only the one returned path.
ui_picker_open:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov r12,rdi
    cmp dword ptr [r12+UI_BACKEND],UI_BACKEND_X11
    jne .absent
    cmp byte ptr [r12+UI_DISPLAY_ENV],0
    je .absent
    call ui_picker_default_dir
    lea r13,[rip+zenity]
    mov eax,21                  # access(path,X_OK)
    mov rdi,r13
    mov esi,1
    syscall
    test eax,eax
    jz .zen_args
    lea r13,[rip+kdialog]
    mov eax,21
    mov rdi,r13
    mov esi,1
    syscall
    test eax,eax
    jnz .absent
    lea rdi,[rip+picker_argv]
    mov [rdi],r13
    lea rax,[rip+kd_select]
    mov [rdi+8],rax
    lea rax,[rip+picker_dir]
    mov [rdi+16],rax
    lea rax,[rip+kd_filter]
    mov [rdi+24],rax
    lea rax,[rip+kd_title_opt]
    mov [rdi+32],rax
    lea rax,[rip+kd_title]
    mov [rdi+40],rax
    mov qword ptr [rdi+48],0
    jmp .launch
.zen_args:
    lea rdi,[rip+picker_arg]
    lea rsi,[rip+zen_filename]
    mov ecx,11
    rep movsb                  # '--filename=' without NUL
    lea rsi,[rip+picker_dir]
1:  lodsb
    test al,al
    jz 2f
    stosb
    jmp 1b
2:  mov ax,'/'
    stosw
    lea rdi,[rip+picker_argv]
    mov [rdi],r13
    lea rax,[rip+zen_select]
    mov [rdi+8],rax
    lea rax,[rip+zen_title]
    mov [rdi+16],rax
    lea rax,[rip+picker_arg]
    mov [rdi+24],rax
    lea rax,[rip+zen_filter]
    mov [rdi+32],rax
    mov qword ptr [rdi+40],0
.launch:
    mov rdi,r12
    call ui_audio_reset          # explicit native modal boundary
    mov rdi,r12
    call ui_clear_held
    mov eax,293                  # pipe2
    lea rdi,[rip+picker_pipe]
    mov esi,0x80000              # CLOEXEC
    syscall
    test eax,eax
    js .error
    mov eax,57                   # fork
    syscall
    test rax,rax
    js .fork_error
    jz .child
    mov r14,rax
    mov eax,SYS_CLOSE
    mov edi,dword ptr [rip+picker_pipe+4]
    syscall
    mov ebx,dword ptr [rip+picker_pipe]
    xor r15d,r15d
.read:
    cmp r15d,513
    jae .drain
    mov eax,SYS_READ
    mov edi,ebx
    lea rsi,[rip+picker_path]
    add rsi,r15
    mov edx,513
    sub edx,r15d
    syscall
    cmp rax,-4
    je .read
    test rax,rax
    jle .read_done
    add r15d,eax
    jmp .read
.drain:
    mov eax,SYS_READ
    mov edi,ebx
    lea rsi,[rip+picker_spill]
    mov edx,256
    syscall
    cmp rax,-4
    je .drain
    test rax,rax
    jg .drain
.read_done:
    mov eax,SYS_CLOSE
    mov edi,ebx
    syscall
.wait_child:
    mov eax,61                   # wait4
    mov rdi,r14
    lea rsi,[rip+picker_status]
    xor edx,edx
    xor r10d,r10d
    syscall
    cmp rax,-4
    je .wait_child
    test rax,rax
    js .error
    mov eax,dword ptr [rip+picker_status]
    test eax,0x7f
    jnz .error
    shr eax,8
    cmp eax,1
    je .cancel
    cmp eax,127
    je .absent
    test eax,eax
    jnz .error
    test r15d,r15d
    jz .cancel
    cmp r15d,512
    ja .error
    lea rsi,[rip+picker_path]
    cmp byte ptr [rsi+r15-1],10
    jne 3f
    dec r15d
3:  test r15d,r15d
    jz .cancel
    cmp byte ptr [rsi+r15-1],13
    jne 4f
    dec r15d
4:  test r15d,r15d
    jz .cancel
    cmp r15d,511
    ja .error
    xor ecx,ecx
.validate:
    cmp ecx,r15d
    jae .path_ok
    mov al,[rsi+rcx]
    test al,al
    jz .error
    cmp al,10
    je .error
    cmp al,13
    je .error
    inc ecx
    jmp .validate
.path_ok:
    lea rdi,[r12+UI_PATH_BUF]
    mov ecx,r15d
    rep movsb
    mov byte ptr [rdi],0
    mov eax,1
    jmp .ret
.child:
    mov eax,SYS_CLOSE
    mov edi,dword ptr [rip+picker_pipe]
    syscall
    mov eax,33                   # dup2
    mov edi,dword ptr [rip+picker_pipe+4]
    mov esi,1
    syscall
    test eax,eax
    js .child_fail
    mov eax,SYS_CLOSE
    mov edi,dword ptr [rip+picker_pipe+4]
    syscall
    # Do not leak active guest host descriptors to the external chooser.
    mov edi,dword ptr [r12+UI_X11_FD]
    call .close_child_fd
    mov edi,dword ptr [r12+UI_AUDIO_FD]
    call .close_child_fd
    mov edi,dword ptr [r12+UI_PAD_FD]
    call .close_child_fd
    mov eax,59                   # execve
    mov rdi,r13
    lea rsi,[rip+picker_argv]
    mov rdx,[r12+UI_ENV_PTR]
    syscall
.child_fail:
    mov eax,SYS_EXIT
    mov edi,127
    syscall
.close_child_fd:
    cmp edi,2
    jle 1f
    mov eax,SYS_CLOSE
    syscall
1:  ret
.fork_error:
    mov eax,SYS_CLOSE
    mov edi,dword ptr [rip+picker_pipe]
    syscall
    mov eax,SYS_CLOSE
    mov edi,dword ptr [rip+picker_pipe+4]
    syscall
.error:
    mov eax,-2
    jmp .ret
.cancel:
    xor eax,eax
    jmp .ret
.absent:
    mov eax,-1
.ret:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
