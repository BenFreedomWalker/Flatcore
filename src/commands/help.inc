; Shared help renderer (FC64).
; Each platform supplies its title, executable name, newline, footer, and a
; filtered array of name/description pointers for commands available there.

fc_cmd_help:
    push rbx
    push r12
    push r13
    push r14
    push r15

    mov r12, fc_help_catalogue
    mov r13, fc_help_catalogue_count

    mov rdi, [os_stdout]
    mov rsi, fc_help_title
    mov rdx, os_write
    call fc_write_cstr
    test rax, rax
    jnz .help_error
    mov rdi, [os_stdout]
    mov rsi, fc_help_newline
    mov rdx, os_write
    call fc_write_cstr
    test rax, rax
    jnz .help_error

    mov rdi, [os_stdout]
    mov rsi, fc_help_usage_prefix
    mov rdx, os_write
    call fc_write_cstr
    test rax, rax
    jnz .help_error

    mov rdi, [os_stdout]
    mov rsi, fc_help_binary
    mov rdx, os_write
    call fc_write_cstr
    test rax, rax
    jnz .help_error

    mov rdi, [os_stdout]
    mov rsi, fc_help_usage_suffix
    mov rdx, os_write
    call fc_write_cstr
    test rax, rax
    jnz .help_error
    mov rdi, [os_stdout]
    mov rsi, fc_help_newline
    mov rdx, os_write
    call fc_write_cstr
    test rax, rax
    jnz .help_error
    mov rdi, [os_stdout]
    mov rsi, fc_help_newline
    mov rdx, os_write
    call fc_write_cstr
    test rax, rax
    jnz .help_error

    mov rdi, [os_stdout]
    mov rsi, fc_help_commands_heading
    mov rdx, os_write
    call fc_write_cstr
    test rax, rax
    jnz .help_error
    mov rdi, [os_stdout]
    mov rsi, fc_help_newline
    mov rdx, os_write
    call fc_write_cstr
    test rax, rax
    jnz .help_error

    xor r14d, r14d
.help_loop:
    cmp r14, r13
    jae .help_footer
    mov rax, r14
    imul rax, 24
    mov r15, rax
    mov rax, [r12 + r15 + 16]
    mov rcx, [fc_help_platform_mask]
    test rax, rcx
    jz .help_next
    mov rbx, [r12 + r15]
    mov rdi, [os_stdout]
    mov rsi, rbx
    mov rdx, os_write
    call fc_write_cstr
    test rax, rax
    jnz .help_error

    mov rdi, rbx
    call fc_strlen
    mov r15, 12
    sub r15, rax
    mov rdi, [os_stdout]
    lea rsi, [fc_help_spaces]
    mov rdx, r15
    mov rcx, os_write
    call fc_write_all
    test rax, rax
    jnz .help_error

    mov rdi, [os_stdout]
    mov rsi, [r12 + r15 + 8]
    mov rdx, os_write
    call fc_write_cstr
    test rax, rax
    jnz .help_error

    mov rdi, [os_stdout]
    mov rsi, fc_help_newline
    mov rdx, os_write
    call fc_write_cstr
    test rax, rax
    jnz .help_error

    inc r14
    jmp .help_loop
.help_next:
    inc r14
    jmp .help_loop

.help_footer:
    mov rdi, [os_stdout]
    mov rsi, fc_help_footer
    mov rdx, os_write
    call fc_write_cstr
    test rax, rax
    jnz .help_error
    xor eax, eax
    jmp .help_return
.help_error:
    mov eax, 1
.help_return:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
