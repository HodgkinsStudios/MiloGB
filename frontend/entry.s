.intel_syntax noprefix
.section .rodata
cli_flag: .asciz "--cli"
gui_flag: .asciz "--gui"
cli_flags:
    .quad f0,f1,f2,f3,f4,f5,f6,f7,f8,f9,f10,f11,0
f0: .asciz "--frames"
f1: .asciz "-f"
f2: .asciz "--info"
f3: .asciz "-i"
f4: .asciz "--version"
f5: .asciz "-v"
f6: .asciz "--dump-fb"
f7: .asciz "-d"
f8: .asciz "--dump-wav"
f9: .asciz "-w"
f10: .asciz "--keys"
f11: .asciz "-k"
.text
.global _start
# GUI is the ordinary launch. Explicit --cli is consumed before forwarding
# the unchanged Linux initial stack, while old unambiguous CLI flags still
# select the original command-line runner.
_start:
    mov r8,[rsp]
    cmp r8,1
    jbe ui_entry
    mov rdi,[rsp+16]
    lea rsi,[rip+cli_flag]
    call entry_eq
    test eax,eax
    jnz .explicit_cli
    mov rdi,[rsp+16]
    lea rsi,[rip+gui_flag]
    call entry_eq
    test eax,eax
    jz .scan
    dec r8
    mov [rsp+8],r8
    add rsp,8
    jmp ui_entry
.explicit_cli:
    dec r8
    mov [rsp+8],r8
    add rsp,8
    jmp cli_entry
.scan:
    mov r9d,1
.arg:
    cmp r9,r8
    jae ui_entry
    mov rdi,[rsp+r9*8+8]
    lea r10,[rip+cli_flags]
.flag:
    mov rsi,[r10]
    test rsi,rsi
    jz .next
    call entry_eq
    test eax,eax
    jnz cli_entry
    add r10,8
    jmp .flag
.next:
    inc r9
    jmp .arg
entry_eq:
    xor ecx,ecx
1:  mov al,[rdi+rcx]
    cmp al,[rsi+rcx]
    jne 2f
    test al,al
    jz 3f
    inc ecx
    jmp 1b
2:  xor eax,eax
    ret
3:  mov eax,1
    ret
