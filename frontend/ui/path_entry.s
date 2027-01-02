.intel_syntax noprefix
.include "core/defs.inc"
.include "frontend/ui/ui_defs.inc"

# A single path field. Native chooser handles locale; X11 fallback accepts
# ordinary ASCII evdev keyboard codes, Shift/CapsLock and editing controls.
.section .rodata
path_lower:
    .byte 0,0,0,0,0,0,0,0,0,0,49,50,51,52,53,54
    .byte 55,56,57,48,45,61,0,0,113,119,101,114,116,121,117,105
    .byte 111,112,91,93,0,0,97,115,100,102,103,104,106,107,108,59
    .byte 39,96,0,92,122,120,99,118,98,110,109,44,46,47,0,0
    .byte 0,32,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    .byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    .byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    .byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    .byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    .byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    .byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    .byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    .byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    .byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    .byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    .byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
path_upper:
    .byte 0,0,0,0,0,0,0,0,0,0,33,64,35,36,37,94
    .byte 38,42,40,41,95,43,0,0,81,87,69,82,84,89,85,73
    .byte 79,80,123,125,0,0,65,83,68,70,71,72,74,75,76,58
    .byte 34,126,0,124,90,88,67,86,66,78,77,60,62,63,0,0
    .byte 0,32,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    .byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    .byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    .byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    .byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    .byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    .byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    .byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    .byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    .byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    .byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    .byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
.text
.global ui_path_begin,ui_path_char,ui_path_key,ui_path_clear
ui_path_begin:
    push rbx
    mov rbx,rdi
    call ui_clear_held
    mov rdi,rbx
    call ui_picker_default_dir
    mov rsi,rax
    lea rdi,[rbx+UI_PATH_BUF]
    xor ecx,ecx
1:  cmp ecx,509
    jae 2f
    mov al,[rsi+rcx]
    test al,al
    jz 2f
    mov [rdi+rcx],al
    inc ecx
    jmp 1b
2:  test ecx,ecx
    jz 3f
    cmp byte ptr [rdi+rcx-1],'/'
    je 3f
    mov byte ptr [rdi+rcx],'/'
    inc ecx
3:  mov byte ptr [rdi+rcx],0
    mov dword ptr [rbx+UI_PATH_LEN],ecx
    pop rbx
    ret
ui_path_clear:
    mov dword ptr [rdi+UI_PATH_LEN],0
    lea rdi,[rdi+UI_PATH_BUF]
    xor eax,eax
    mov ecx,64
    rep stosq
    ret
ui_path_char:
    xor eax,eax
    cmp esi,27
    je .cancel
    cmp esi,10
    je .confirm
    cmp esi,13
    je .confirm
    cmp esi,1
    je .clear
    cmp esi,21
    je .clear
    cmp esi,8
    je .backspace
    cmp esi,127
    je .backspace
    cmp esi,32
    jb .done
    cmp esi,255
    ja .done
    mov ecx,dword ptr [rdi+UI_PATH_LEN]
    cmp ecx,511
    jae .done
    mov byte ptr [rdi+UI_PATH_BUF+rcx],sil
    inc ecx
    mov byte ptr [rdi+UI_PATH_BUF+rcx],0
    mov dword ptr [rdi+UI_PATH_LEN],ecx
.done:
    ret
.clear:
    jmp ui_path_clear
.backspace:
    mov ecx,dword ptr [rdi+UI_PATH_LEN]
    test ecx,ecx
    jz .done
1:  dec ecx
    mov dl,byte ptr [rdi+UI_PATH_BUF+rcx]
    and dl,0xc0
    cmp dl,0x80
    jne 2f
    test ecx,ecx
    jnz 1b
2:  mov byte ptr [rdi+UI_PATH_BUF+rcx],0
    mov dword ptr [rdi+UI_PATH_LEN],ecx
    ret
.cancel:
    mov eax,UI_ACT_MENU
    ret
.confirm:
    mov eax,UI_ACT_CONFIRM
    ret

ui_path_key:
    cmp esi,9
    je .key_esc
    cmp esi,36
    je .key_enter
    cmp esi,22
    je .key_back
    cmp esi,119
    je .key_back
    test edx,4
    jz .printable
    cmp esi,38
    je .key_clear
    cmp esi,30
    je .key_clear
    xor eax,eax
    ret
.printable:
    cmp esi,255
    ja .key_ignore
    lea rcx,[rip+path_lower]
    movzx eax,byte ptr [rcx+rsi]
    test eax,eax
    jz .key_ignore
    and edx,3
    cmp eax,'a'
    jb .key_symbol
    cmp eax,'z'
    ja .key_symbol
    test edx,edx
    jz .key_lower
    cmp edx,3
    je .key_lower
    jmp .key_upper
.key_symbol:
    test edx,1
    jz .key_lower
.key_upper:
    lea rcx,[rip+path_upper]
    movzx eax,byte ptr [rcx+rsi]
.key_lower:
    mov esi,eax
    jmp ui_path_char
.key_ignore:
    xor eax,eax
    ret
.key_esc:
    mov esi,27
    jmp ui_path_char
.key_enter:
    mov esi,13
    jmp ui_path_char
.key_back:
    mov esi,8
    jmp ui_path_char
.key_clear:
    mov esi,1
    jmp ui_path_char
