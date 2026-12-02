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
    test r14d, r14d
    jz .uptime_default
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
.uptime_default:
    ; Default procps-style compact line: HH:MM:SS up H:MM.
    mov rdi, fc_cmd_uptime_now_ns
    call os_get_time
    test eax, eax
    jnz .uptime_error
    mov rax, [fc_cmd_uptime_now_ns]
    mov rcx, 1000000000
    xor edx, edx
    div rcx
    xor edx, edx
    mov ecx, 86400
    div rcx
    mov rax, rdx
    xor edx, edx
    mov ecx, 3600
    div rcx
    mov [fc_cmd_uptime_since_hour], rax
    mov rax, rdx
    xor edx, edx
    mov ecx, 60
    div rcx
    mov [fc_cmd_uptime_since_minute], rax
    mov [fc_cmd_uptime_since_second], rdx

    mov r12, fc_cmd_uptime_since_buffer
    mov byte [r12], ' '
    inc r12
    mov rax, [fc_cmd_uptime_since_hour]
    xor edx, edx
    mov ecx, 10
    div rcx
    add al, '0'
    add dl, '0'
    mov [r12], al
    mov [r12 + 1], dl
    add r12, 2
    mov byte [r12], ':'
    inc r12
    mov rax, [fc_cmd_uptime_since_minute]
    xor edx, edx
    mov ecx, 10
    div rcx
    add al, '0'
    add dl, '0'
    mov [r12], al
    mov [r12 + 1], dl
    add r12, 2
    mov byte [r12], ':'
    inc r12
    mov rax, [fc_cmd_uptime_since_second]
    xor edx, edx
    mov ecx, 10
    div rcx
    add al, '0'
    add dl, '0'
    mov [r12], al
    mov [r12 + 1], dl
    add r12, 2
    mov byte [r12], ' '
    inc r12
    mov byte [r12], 'u'
    mov byte [r12 + 1], 'p'
    mov byte [r12 + 2], ' '
    add r12, 3

    ; Total elapsed hours, followed by two-digit minutes.
    mov rax, [fc_cmd_uptime_seconds]
    xor edx, edx
    mov ecx, 3600
    div rcx
    mov rdi, rax
    mov rsi, r12
    mov edx, 32
    call fc_u64toa
    test rax, rax
    js .uptime_error
    add r12, rax
    mov byte [r12], ':'
    inc r12
    mov rax, [fc_cmd_uptime_seconds]
    xor edx, edx
    mov ecx, 3600
    div rcx
    mov rax, rdx
    xor edx, edx
    mov ecx, 60
    div rcx
    xor edx, edx
    mov ecx, 10
    div rcx
    add al, '0'
    add dl, '0'
    mov [r12], al
    mov [r12 + 1], dl
    add r12, 2
    mov byte [r12], 10
    mov byte [r12 + 1], 0

    mov rdi, [os_stdout]
    mov rsi, fc_cmd_uptime_since_buffer
    mov rdx, os_write
    call fc_write_cstr
    test eax, eax
    jnz .uptime_error
    xor eax, eax
    jmp .uptime_return

.uptime_since:
    mov rdi, fc_cmd_uptime_seconds
    call os_get_uptime
    test eax, eax
    jnz .uptime_error
    mov rdi, fc_cmd_uptime_now_ns
    call os_get_time
    test eax, eax
    jnz .uptime_error
    mov rax, [fc_cmd_uptime_now_ns]
    xor edx, edx
    mov rcx, 1000000000
    div rcx
    sub rax, [fc_cmd_uptime_seconds]
    mov rdi, rax
    mov rsi, fc_cmd_uptime_since_buffer
    call fc_uptime_format_datetime
    mov rdi, [os_stdout]
    mov rsi, fc_cmd_uptime_since_buffer
    mov rdx, os_write
    call fc_write_cstr
    test eax, eax
    jnz .uptime_error
    xor eax, eax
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


; Format a Unix timestamp as YYYY-MM-DD HH:MM:SS UTC.
; Input RDI=seconds since Unix epoch, RSI=output buffer.
; The conversion is Gregorian and timezone-independent (UTC).
fc_uptime_format_datetime:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov r12, rsi

    ; Split into whole days and time-of-day.
    mov rax, rdi
    xor edx, edx
    mov ecx, 86400
    div rcx
    mov r14, rax                ; days since 1970-01-01
    mov rax, rdx
    xor edx, edx
    mov ecx, 3600
    div rcx
    mov [fc_cmd_uptime_since_hour], rax
    mov rax, rdx
    xor edx, edx
    mov ecx, 60
    div rcx
    mov [fc_cmd_uptime_since_minute], rax
    mov [fc_cmd_uptime_since_second], rdx

    ; Gregorian civil-from-days conversion (UTC).
    lea rax, [r14 + 719468]
    xor edx, edx
    mov ecx, 146097
    div rcx
    mov r15, rax                ; 400-year era
    mov r8, rdx                 ; day of era

    ; year-of-era = (doe - doe/1460 + doe/36524 - doe/146096) / 365
    mov rax, r8
    xor edx, edx
    mov ecx, 1460
    div rcx
    mov r9, rax
    mov rax, r8
    xor edx, edx
    mov ecx, 36524
    div rcx
    mov r10, rax
    mov rax, r8
    xor edx, edx
    mov ecx, 146096
    div rcx
    mov r11, rax
    mov rax, r8
    sub rax, r9
    add rax, r10
    sub rax, r11
    xor edx, edx
    mov ecx, 365
    div rcx
    mov rbx, rax                ; year-of-era

    ; day-of-year = doe - (365*yoe + yoe/4 - yoe/100)
    mov rax, rbx
    xor edx, edx
    mov ecx, 100
    div rcx
    mov r9, rax                 ; year-of-era / 100

    mov rax, rbx
    imul rax, 365
    mov rcx, rbx
    shr rcx, 2
    add rax, rcx
    sub rax, r9
    mov r13, r8
    sub r13, rax                ; day-of-year

    ; March-based month index and day of month.
    mov rax, r13
    imul rax, 5
    add rax, 2
    xor edx, edx
    mov ecx, 153
    div rcx
    mov r10, rax                ; month-prime

    mov rax, r10
    imul rax, 153
    add rax, 2
    xor edx, edx
    mov ecx, 5
    div rcx
    mov r11, rax
    mov rax, r13
    sub rax, r11
    inc rax
    mov [fc_cmd_uptime_since_day], rax

    mov rax, r10
    cmp rax, 10
    jae .month_after_jan
    add rax, 3
    jmp .month_ready
.month_after_jan:
    sub rax, 9
.month_ready:
    mov [fc_cmd_uptime_since_month], rax

    ; Calendar year = era*400 + year-of-era, plus one for Jan/Feb.
    imul rax, r15, 400
    add rax, rbx
    cmp qword [fc_cmd_uptime_since_month], 2
    ja .year_ready
    inc rax
.year_ready:
    mov [fc_cmd_uptime_since_year], rax

    ; Emit YYYY-MM-DD HH:MM:SS UTC and a newline.
    mov rdi, rax
    mov rsi, r12
    mov edx, 16
    call fc_u64toa
    test rax, rax
    js .format_error
    add r12, rax
    mov byte [r12], '-'
    inc r12

    mov rax, [fc_cmd_uptime_since_month]
    xor edx, edx
    mov ecx, 10
    div rcx
    add al, '0'
    add dl, '0'
    mov [r12], al
    mov [r12 + 1], dl
    add r12, 2
    mov byte [r12], '-'
    inc r12

    mov rax, [fc_cmd_uptime_since_day]
    xor edx, edx
    mov ecx, 10
    div rcx
    add al, '0'
    add dl, '0'
    mov [r12], al
    mov [r12 + 1], dl
    add r12, 2
    mov byte [r12], ' '
    inc r12

    mov rax, [fc_cmd_uptime_since_hour]
    xor edx, edx
    mov ecx, 10
    div rcx
    add al, '0'
    add dl, '0'
    mov [r12], al
    mov [r12 + 1], dl
    add r12, 2
    mov byte [r12], ':'
    inc r12

    mov rax, [fc_cmd_uptime_since_minute]
    xor edx, edx
    mov ecx, 10
    div rcx
    add al, '0'
    add dl, '0'
    mov [r12], al
    mov [r12 + 1], dl
    add r12, 2
    mov byte [r12], ':'
    inc r12

    mov rax, [fc_cmd_uptime_since_second]
    xor edx, edx
    mov ecx, 10
    div rcx
    add al, '0'
    add dl, '0'
    mov [r12], al
    mov [r12 + 1], dl
    add r12, 2
    mov byte [r12], ' '
    mov byte [r12 + 1], 'U'
    mov byte [r12 + 2], 'T'
    mov byte [r12 + 3], 'C'
    mov byte [r12 + 4], 10
    mov byte [r12 + 5], 0
    xor eax, eax
    jmp .format_done
.format_error:
    mov eax, -1
.format_done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
