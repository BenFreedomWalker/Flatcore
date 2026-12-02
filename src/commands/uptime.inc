; Shared uptime command (FC64).
; Reports elapsed system uptime. Platform-specific retrieval is os_get_uptime.

fc_cmd_uptime:
    push rbx
    push r12
    push r13
    push r14
    sub rsp, 8
    mov r12, rdi
    mov r13, rsi
    xor r14d, r14d              ; pretty output flag
    cmp r12, 1
    jbe .uptime_fetch
    mov rbx, 1
.uptime_options:
    cmp rbx, r12
    jae .uptime_fetch
    mov rdi, [r13 + rbx * 8]
    mov rsi, fc_cmd_uptime_opt_pretty
    call fc_streq
    test eax, eax
    jnz .uptime_pretty
    mov rdi, [r13 + rbx * 8]
    mov rsi, fc_cmd_uptime_short_pretty
    call fc_streq
    test eax, eax
    jnz .uptime_pretty
    mov rdi, [r13 + rbx * 8]
    mov rsi, fc_cmd_uptime_opt_help
    call fc_streq
    test eax, eax
    jnz .uptime_help
    mov rdi, [r13 + rbx * 8]
    mov rsi, fc_cmd_uptime_short_help
    call fc_streq
    test eax, eax
    jnz .uptime_help
    mov rdi, [r13 + rbx * 8]
    mov rsi, fc_cmd_uptime_opt_version
    call fc_streq
    test eax, eax
    jnz .uptime_version
    mov rdi, [r13 + rbx * 8]
    mov rsi, fc_cmd_uptime_short_version
    call fc_streq
    test eax, eax
    jnz .uptime_version
    mov rdi, [r13 + rbx * 8]
    mov rsi, fc_cmd_uptime_opt_since
    call fc_streq
    test eax, eax
    jnz .uptime_since
    mov rdi, [r13 + rbx * 8]
    mov rsi, fc_cmd_uptime_short_since
    call fc_streq
    test eax, eax
    jnz .uptime_since
    mov eax, 2
    jmp .uptime_return
.uptime_pretty:
    mov r14d, 1
    inc rbx
    jmp .uptime_options
.uptime_fetch:
    mov rdi, fc_cmd_uptime_seconds
    call os_get_uptime
    test eax, eax
    jnz .uptime_error
    mov rax, [fc_cmd_uptime_seconds]
    mov rdi, rax
    xor edx, edx
    mov ecx, 86400
    div rcx
    mov [fc_cmd_uptime_days], rax
    mov rax, rdx
    xor edx, edx
    mov ecx, 3600
    div rcx
    mov [fc_cmd_uptime_hours], rax
    mov rax, rdx
    xor edx, edx
    mov ecx, 60
    div rcx
    mov [fc_cmd_uptime_minutes], rax
    mov [fc_cmd_uptime_remainder], rdx

    mov rdi, [os_stdout]
    mov rsi, fc_cmd_uptime_up
    mov rdx, os_write
    call fc_write_cstr
    test eax, eax
    jnz .uptime_error
    cmp qword [fc_cmd_uptime_days], 0
    je .uptime_hours
    mov rdi, [fc_cmd_uptime_days]
    mov rsi, fc_cmd_uptime_number
    mov edx, 32
    call fc_u64toa
    mov rdi, [os_stdout]
    mov rsi, fc_cmd_uptime_number
    mov rdx, os_write
    call fc_write_cstr
    mov rdi, [os_stdout]
    mov rsi, fc_cmd_uptime_day_suffix
    mov rdx, os_write
    call fc_write_cstr
.uptime_hours:
    cmp qword [fc_cmd_uptime_hours], 0
    jne .uptime_print_hours
    cmp qword [fc_cmd_uptime_days], 0
    je .uptime_minutes
.uptime_print_hours:
    mov rdi, [fc_cmd_uptime_hours]
    mov rsi, fc_cmd_uptime_number
    mov edx, 32
    call fc_u64toa
    mov rdi, [os_stdout]
    mov rsi, fc_cmd_uptime_number
    mov rdx, os_write
    call fc_write_cstr
    mov rdi, [os_stdout]
    mov rsi, fc_cmd_uptime_hour_suffix
    mov rdx, os_write
    call fc_write_cstr
.uptime_minutes:
    mov rdi, [fc_cmd_uptime_minutes]
    mov rsi, fc_cmd_uptime_number
    mov edx, 32
    call fc_u64toa
    mov rdi, [os_stdout]
    mov rsi, fc_cmd_uptime_number
    mov rdx, os_write
    call fc_write_cstr
    mov rdi, [os_stdout]
    mov rsi, fc_cmd_uptime_minute_suffix
    mov rdx, os_write
    call fc_write_cstr
    test r14d, r14d
    jnz .uptime_newline
    mov rdi, [os_stdout]
    mov rsi, fc_cmd_uptime_comma
    mov rdx, os_write
    call fc_write_cstr
    mov rdi, [fc_cmd_uptime_remainder]
    mov rsi, fc_cmd_uptime_number
    mov edx, 32
    call fc_u64toa
    mov rdi, [os_stdout]
    mov rsi, fc_cmd_uptime_number
    mov rdx, os_write
    call fc_write_cstr
    mov rdi, [os_stdout]
    mov rsi, fc_cmd_uptime_second_suffix
    mov rdx, os_write
    call fc_write_cstr
.uptime_newline:
    mov rdi, [os_stdout]
    mov rsi, fc_cmd_uptime_newline
    mov rdx, os_write
    call fc_write_cstr
    xor eax, eax
    jmp .uptime_return
.uptime_since:
    mov rdi, [os_stderr]
    mov rsi, fc_cmd_uptime_since_unavailable
    mov rdx, os_write
    call fc_write_cstr
    mov eax, 1
    jmp .uptime_return
.uptime_help:
    mov rdi, [os_stdout]
    mov rsi, fc_cmd_uptime_help_text
    mov rdx, os_write
    call fc_write_cstr
    xor eax, eax
    jmp .uptime_return
.uptime_version:
    mov rdi, [os_stdout]
    mov rsi, fc_cmd_uptime_version_text
    mov rdx, os_write
    call fc_write_cstr
    xor eax, eax
    jmp .uptime_return
.uptime_error:
    mov rdi, [os_stderr]
    mov rsi, fc_cmd_uptime_error_text
    mov rdx, os_write
    call fc_write_cstr
    mov eax, 1
.uptime_return:
    add rsp, 8
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
