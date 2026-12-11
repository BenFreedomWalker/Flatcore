; Native Windows 95/98 PE32 backend.
; This is PE32/x86 and intentionally uses only ANSI Kernel32 APIs available
; on Windows 95. The x86 handlers use the shared command registry and data,
; with platform-specific implementations for the FC64 runtime commands.

macro invoke function,[argument]
{
    reverse
        push argument
    common
    call [function]
}

FC32 = 1
format PE console
entry start

section '.text' code readable executable

start:
    invoke GetStdHandle, -10
    mov [stdin_handle], eax
    invoke GetStdHandle, -11
    mov [stdout_handle], eax
    invoke GetStdHandle, -12
    mov [stderr_handle], eax

    call [GetCommandLineA]
    test eax, eax
    jz startup_error
    mov esi, eax
    mov edi, command_line_buffer
    mov ecx, 32768
.copy_command_line:
    mov al, [esi]
    mov [edi], al
    inc esi
    inc edi
    test al, al
    jz .command_line_copied
    loop .copy_command_line
    jmp startup_error
.command_line_copied:
    mov esi, command_line_buffer
    cmp byte [esi], '"'
    jne .skip_exe_plain
    inc esi
.skip_exe_quoted:
    cmp byte [esi], 0
    je .skip_exe_done
    cmp byte [esi], '"'
    je .skip_exe_quote_end
    inc esi
    jmp .skip_exe_quoted
.skip_exe_quote_end:
    inc esi
    jmp .skip_exe_done
.skip_exe_plain:
    cmp byte [esi], 0
    je .skip_exe_done
    cmp byte [esi], ' '
    je .skip_exe_done
    cmp byte [esi], 9
    je .skip_exe_done
    inc esi
    jmp .skip_exe_plain
.skip_exe_done:
    call skip_spaces
    mov edi, command_buffer
    xor ecx, ecx
.copy_command:
    mov al, [esi]
    test al, al
    jz .command_done
    cmp al, ' '
    je .command_done
    cmp al, 9
    je .command_done
    cmp ecx, 255
    jae startup_error
    mov [edi], al
    inc esi
    inc edi
    inc ecx
    jmp .copy_command
.command_done:
    mov byte [edi], 0
    test ecx, ecx
    jz no_command
    call skip_spaces
    call fc32_parse_argv
    cmp eax, -1
    je startup_error

    call fc32_dispatch
    jmp exit_process

show_help:
    call fc32_cmd_help
    jmp exit_success

echo_command:
    push ebx
    push esi
    push edi
    push ebp
    mov ebp, eax
    mov ebx, edx
    mov esi, 1
    mov edi, 1
    mov byte [echo_has_argument], 0
    cmp ebp, 1
    jbe .echo_finish
    mov esi, [ebx + 4]
    mov edi, echo_no_newline_option
    call string_equal
    test eax, eax
    jnz .echo_no_newline
    mov esi, 1
    mov edi, 1
    jmp .echo_loop
.echo_no_newline:
    mov esi, 2
    xor edi, edi
.echo_loop:
    cmp esi, ebp
    jae .echo_finish
    cmp byte [echo_has_argument], 0
    je .echo_argument
    push esi
    mov esi, fc_cmd_space
    mov edx, 1
    call write_stdout_n
    pop esi
.echo_argument:
    mov byte [echo_has_argument], 1
    mov eax, [ebx + esi * 4]
    mov [source_path], eax
    push esi
    mov esi, eax
    call string_length
    mov edx, eax
    mov esi, [source_path]
    call write_stdout_n
    pop esi
    inc esi
    jmp .echo_loop
.echo_finish:
    test edi, edi
    jz .echo_return
    mov esi, newline
    mov edx, 2
    call write_stdout_n
.echo_return:
    xor eax, eax
    pop ebp
    pop edi
    pop esi
    pop ebx
    ret

pwd_command:
    cmp eax, 1
    jne usage_error
    invoke GetCurrentDirectoryA, 4096, cwd_buffer
    test eax, eax
    jz api_error
    mov edx, eax
    mov esi, cwd_buffer
    call write_stdout_n
    mov esi, newline
    mov edx, 2
    call write_stdout_n
    jmp exit_success

mkdir_command:
    cmp eax, 1
    jbe usage_error
    mov dword [path_index], 1
    mov byte [operation_failed], 0
.mkdir_operand:
    mov ecx, [path_index]
    cmp ecx, [fc32_argc]
    jae .mkdir_done
    mov eax, [fc32_argv + ecx * 4]
    invoke CreateDirectoryA, eax, 0
    test eax, eax
    jnz .mkdir_next
    mov byte [operation_failed], 1
    mov esi, api_error_text
    call write_stderr
.mkdir_next:
    inc dword [path_index]
    jmp .mkdir_operand
.mkdir_done:
    movzx eax, byte [operation_failed]
    jmp exit_process

rmdir_command:
    cmp eax, 1
    jbe usage_error
    mov dword [path_index], 1
    mov byte [operation_failed], 0
.rmdir_operand:
    mov ecx, [path_index]
    cmp ecx, [fc32_argc]
    jae .rmdir_done
    mov eax, [fc32_argv + ecx * 4]
    invoke RemoveDirectoryA, eax
    test eax, eax
    jnz .rmdir_next
    mov byte [operation_failed], 1
    mov esi, api_error_text
    call write_stderr
.rmdir_next:
    inc dword [path_index]
    jmp .rmdir_operand
.rmdir_done:
    movzx eax, byte [operation_failed]
    jmp exit_process

rm_command:
    cmp eax, 1
    jbe usage_error
    mov dword [path_index], 1
    mov byte [operation_failed], 0
.rm_operand:
    mov ecx, [path_index]
    cmp ecx, [fc32_argc]
    jae .rm_done
    mov eax, [fc32_argv + ecx * 4]
    invoke DeleteFileA, eax
    test eax, eax
    jnz .rm_next
    mov byte [operation_failed], 1
    mov esi, api_error_text
    call write_stderr
.rm_next:
    inc dword [path_index]
    jmp .rm_operand
.rm_done:
    movzx eax, byte [operation_failed]
    jmp exit_process

touch_command:
    cmp eax, 1
    jbe usage_error
    mov dword [path_index], 1
    mov byte [operation_failed], 0
.touch_operand:
    mov ecx, [path_index]
    cmp ecx, [fc32_argc]
    jae .touch_done
    mov eax, [fc32_argv + ecx * 4]
    invoke CreateFileA, eax, 40000000h, 0, 0, 4, 80h, 0
    cmp eax, -1
    je .touch_error
    mov [file_handle], eax
    invoke GetSystemTimeAsFileTime, current_file_time
    invoke SetFileTime, [file_handle], 0, 0, current_file_time
    test eax, eax
    jz .touch_close_error
    invoke CloseHandle, [file_handle]
    inc dword [path_index]
    jmp .touch_operand
.touch_close_error:
    invoke CloseHandle, [file_handle]
.touch_error:
    mov byte [operation_failed], 1
    mov esi, api_error_text
    call write_stderr
    inc dword [path_index]
    jmp .touch_operand
.touch_done:
    movzx eax, byte [operation_failed]
    jmp exit_process

cat_stream:
.cat_read:
    push bytes_read
    push 4096
    push io_buffer
    push dword [file_handle]
    call fc32_read
    add esp, 16
    test eax, eax
    jz .cat_stream_error
    mov edx, [bytes_read]
    test edx, edx
    jz .cat_stream_done
    mov esi, io_buffer
    call write_stdout_n
    test eax, eax
    jnz .cat_stream_error
    jmp .cat_read
.cat_stream_error:
    mov eax, 1
    ret
.cat_stream_done:
    xor eax, eax
    ret

cat_report_error:
    mov esi, fc_cmd_cat_error_text
    mov edx, fc_cmd_cat_error_length
    invoke WriteFile, [stderr_handle], esi, edx, bytes_written, 0
    ret

cat_command:
    mov byte [cat_failed], 0
    mov dword [cat_index], 1
    cmp dword [fc32_argc], 1
    jne .cat_operand
    mov eax, [stdin_handle]
    mov [file_handle], eax
    call cat_stream
    test eax, eax
    jz .cat_done
    mov byte [cat_failed], 1
    call cat_report_error
    jmp .cat_done
.cat_operand:
    mov ecx, [cat_index]
    cmp ecx, [fc32_argc]
    jae .cat_done
    mov eax, [fc32_argv + ecx * 4]
    mov [source_path], eax
    mov esi, eax
    mov edi, fc_cmd_cat_stdin_name
    call string_equal
    test eax, eax
    jnz .cat_stdin
    invoke CreateFileA, [source_path], 80000000h, 1, 0, 3, 80h, 0
    cmp eax, -1
    je .cat_open_error
    mov [file_handle], eax
    call cat_stream
    push eax
    invoke CloseHandle, [file_handle]
    pop eax
    test eax, eax
    jz .cat_next_operand
    mov byte [cat_failed], 1
    call cat_report_error
    jmp .cat_next_operand
.cat_stdin:
    mov eax, [stdin_handle]
    mov [file_handle], eax
    call cat_stream
    test eax, eax
    jz .cat_next_operand
    mov byte [cat_failed], 1
    call cat_report_error
    jmp .cat_next_operand
.cat_open_error:
    mov byte [cat_failed], 1
    call cat_report_error
.cat_next_operand:
    inc dword [cat_index]
    jmp .cat_operand
.cat_done:
    movzx eax, byte [cat_failed]
    jmp exit_process

head_stream:
    mov dword [head_lines_remaining], 10
.head_read:
    push bytes_read
    push 4096
    push io_buffer
    push dword [file_handle]
    call fc32_read
    add esp, 16
    test eax, eax
    jz .head_error
    mov ecx, [bytes_read]
    test ecx, ecx
    jz .head_success
    xor edx, edx
.head_scan:
    cmp edx, ecx
    jae .head_emit_chunk
    cmp byte [io_buffer + edx], 10
    jne .head_scan_next
    dec dword [head_lines_remaining]
    inc edx
    cmp dword [head_lines_remaining], 0
    je .head_emit_final
    jmp .head_scan
.head_scan_next:
    inc edx
    jmp .head_scan
.head_emit_final:
    mov esi, io_buffer
    call write_stdout_n
    test eax, eax
    jnz .head_error
    jmp .head_success
.head_emit_chunk:
    mov edx, ecx
    mov esi, io_buffer
    call write_stdout_n
    test eax, eax
    jnz .head_error
    jmp .head_read
.head_success:
    xor eax, eax
    ret
.head_error:
    mov eax, 1
    ret

; FC32 backend read adapter matching the shared os_read result convention.
; ERROR_BROKEN_PIPE and ERROR_HANDLE_EOF are successful zero-byte reads.
; fc32_read(handle, buffer, byte_count, out_bytes_read) -> EAX=0/-1.
fc32_read:
    push ebx
    push esi
    push edi
    push ebp
    mov ebx, [esp + 20]
    mov esi, [esp + 24]
    mov edi, [esp + 28]
    mov ebp, [esp + 32]
    invoke ReadFile, ebx, esi, edi, ebp, 0
    test eax, eax
    jnz .read_success
    call [GetLastError]
    cmp eax, 109
    je .read_eof
    cmp eax, 38
    jne .read_failure
.read_eof:
    mov dword [ebp], 0
.read_success:
    xor eax, eax
    jmp .read_done
.read_failure:
    mov eax, -1
.read_done:
    pop ebp
    pop edi
    pop esi
    pop ebx
    ret

head_command:
    cmp dword [fc32_argc], 1
    jz .head_stdin
    cmp dword [fc32_argc], 2
    jne usage_error
    mov eax, [fc32_argv + 4]
    mov [source_path], eax
    mov esi, eax
    mov edi, fc_cmd_cat_stdin_name
    call string_equal
    test eax, eax
    jnz .head_stdin
    invoke CreateFileA, [source_path], 80000000h, 1, 0, 3, 80h, 0
    cmp eax, -1
    je api_error
    mov [file_handle], eax
    call head_stream
    push eax
    invoke CloseHandle, [file_handle]
    pop eax
    jmp exit_process
.head_stdin:
    mov eax, [stdin_handle]
    mov [file_handle], eax
    call head_stream
    jmp exit_process

cp_command:
    cmp eax, 3
    jne usage_error
    mov eax, [edx + 4]
    mov [source_path], eax
    mov eax, [edx + 8]
    invoke CopyFileA, [source_path], eax, 0
    test eax, eax
    jz api_error
    jmp exit_success

mv_command:
    cmp eax, 3
    jne usage_error
    mov eax, [edx + 4]
    mov [source_path], eax
    mov eax, [edx + 8]
    invoke MoveFileA, [source_path], eax
    test eax, eax
    jz api_error
    jmp exit_success

ls_command:
    cmp eax, 1
    je .ls_default_path
    cmp eax, 2
    jne usage_error
    mov eax, [edx + 4]
    jmp .ls_use_path
.ls_default_path:
    mov eax, dot_path
.ls_use_path:
    mov esi, eax
    mov edi, find_pattern
    xor ecx, ecx
.ls_copy_path:
    mov al, [esi]
    test al, al
    jz .ls_path_done
    cmp ecx, 250
    jae usage_error
    mov [edi], al
    inc esi
    inc edi
    inc ecx
    jmp .ls_copy_path
.ls_path_done:
    test ecx, ecx
    jz .ls_append_star
    cmp byte [edi - 1], '\'
    je .ls_append_star
    cmp byte [edi - 1], '/'
    je .ls_append_star
    mov byte [edi], '\'
    inc edi
.ls_append_star:
    mov byte [edi], '*'
    inc edi
    mov byte [edi], 0
    invoke FindFirstFileA, find_pattern, find_data
    cmp eax, -1
    je api_error
    mov [find_handle], eax
.ls_entry:
    mov esi, find_name
    call string_length
    test eax, eax
    jz .ls_next
    mov edx, eax
    mov esi, find_name
    call write_stdout_n
    mov esi, newline
    mov edx, 2
    call write_stdout_n
.ls_next:
    invoke FindNextFileA, [find_handle], find_data
    test eax, eax
    jnz .ls_entry
    invoke FindClose, [find_handle]
    jmp exit_success

basename_command:
    cmp eax, 2
    jne usage_error
    mov eax, [edx + 4]
    mov [source_path], eax
    mov esi, eax
    call string_length
    mov [path_length], eax
    cmp dword [path_length], 0
    je .basename_empty
    cmp dword [path_length], 1
    jne .basename_trim
    mov esi, [source_path]
    mov al, [esi]
    cmp al, '/'
    je .basename_root
    cmp al, '\'
    je .basename_root
.basename_trim:
    mov ecx, [path_length]
    cmp ecx, 3
    jne .basename_trim_loop
    mov esi, [source_path]
    cmp byte [esi + 1], ':'
    jne .basename_trim_loop
    mov al, [esi + 2]
    cmp al, '/'
    je .basename_drive_root
    cmp al, '\'
    je .basename_drive_root
.basename_trim_loop:
    mov ecx, [path_length]
    cmp ecx, 1
    jbe .basename_find
    mov esi, [source_path]
    mov al, [esi + ecx - 1]
    cmp al, '/'
    je .basename_trim_one
    cmp al, '\'
    jne .basename_find
.basename_trim_one:
    dec dword [path_length]
    jmp .basename_trim_loop
.basename_drive_root:
    mov esi, [source_path]
    add esi, 2
    mov edx, 1
    call write_stdout_n
    jmp .basename_newline
.basename_root:
    mov esi, [source_path]
    mov edx, 1
    call write_stdout_n
    jmp .basename_newline
.basename_find:
    mov ecx, [path_length]
.basename_scan:
    test ecx, ecx
    jz .basename_start
    dec ecx
    mov esi, [source_path]
    mov al, [esi + ecx]
    cmp al, '/'
    je .basename_found
    cmp al, '\'
    jne .basename_scan
.basename_found:
    inc ecx
.basename_start:
    mov esi, [source_path]
    add esi, ecx
    mov edx, [path_length]
    sub edx, ecx
    call write_stdout_n
.basename_newline:
    mov esi, newline
    mov edx, 2
    call write_stdout_n
    jmp exit_success
.basename_empty:
    mov esi, newline
    mov edx, 2
    call write_stdout_n
    jmp exit_success

dirname_command:
    cmp eax, 2
    jne usage_error
    mov eax, [edx + 4]
    mov [source_path], eax
    mov esi, eax
    call string_length
    mov [path_length], eax
    cmp eax, 0
    je .dirname_dot
.dirname_trim:
    mov ecx, [path_length]
    cmp ecx, 1
    jbe .dirname_root_check
    mov esi, [source_path]
    mov al, [esi + ecx - 1]
    cmp al, '/'
    je .dirname_trim_one
    cmp al, '\'
    jne .dirname_scan_start
.dirname_trim_one:
    dec dword [path_length]
    jmp .dirname_trim
.dirname_root_check:
    mov esi, [source_path]
    mov al, [esi]
    cmp al, '/'
    je .dirname_root
    cmp al, '\'
    je .dirname_root
.dirname_scan_start:
    mov ecx, [path_length]
.dirname_scan:
    test ecx, ecx
    jz .dirname_no_separator
    dec ecx
    mov esi, [source_path]
    mov al, [esi + ecx]
    cmp al, '/'
    je .dirname_separator
    cmp al, '\'
    jne .dirname_scan
.dirname_separator:
    test ecx, ecx
    jz .dirname_root
    cmp ecx, 2
    jne .dirname_prefix
    mov esi, [source_path]
    cmp byte [esi + 1], ':'
    jne .dirname_prefix
    mov edx, 3
    jmp .dirname_write
.dirname_prefix:
    mov edx, ecx
.dirname_write:
    mov esi, [source_path]
    call write_stdout_n
    jmp .dirname_newline
.dirname_no_separator:
    mov esi, [source_path]
    cmp dword [path_length], 2
    jb .dirname_dot
    cmp byte [esi + 1], ':'
    jne .dirname_dot
    mov edx, 2
    call write_stdout_n
    jmp .dirname_newline
.dirname_root:
    mov esi, [source_path]
    mov edx, 1
    call write_stdout_n
    jmp .dirname_newline
.dirname_dot:
    mov esi, dot_path
    mov edx, 1
    call write_stdout_n
.dirname_newline:
    mov esi, newline
    mov edx, 2
    call write_stdout_n
    jmp exit_success

stat_command:
    cmp eax, 2
    jne usage_error
    mov eax, [edx + 4]
    mov [source_path], eax
    invoke FindFirstFileA, eax, find_data
    cmp eax, -1
    je api_error
    mov [find_handle], eax
    mov esi, stat_file_prefix
    call write_stdout
    mov esi, [source_path]
    call write_stdout
    mov esi, newline
    mov edx, 2
    call write_stdout_n
    mov esi, stat_size_prefix
    call write_stdout
    mov eax, dword [find_data + 32]
    mov edx, dword [find_data + 28]
    call write_u64
    mov esi, stat_bytes_suffix
    call write_stdout
    mov eax, dword [find_data]
    test eax, 10h
    jz .stat_regular
    mov esi, stat_type_directory
    jmp .stat_type
.stat_regular:
    mov esi, stat_type_file
.stat_type:
    mov esi, stat_type_prefix
    call write_stdout
    test dword [find_data], 10h
    jz .stat_type_file_name
    mov esi, stat_type_directory
    jmp .stat_type_print
.stat_type_file_name:
    mov esi, stat_type_file
.stat_type_print:
    call write_stdout
    mov esi, newline
    mov edx, 2
    call write_stdout_n
    invoke FindClose, [find_handle]
    jmp exit_success

uptime_command:
    cmp eax, 1
    je .uptime_default
    cmp eax, 2
    jne .uptime_usage
    mov eax, [edx + 4]
    mov [source_path], eax
    mov esi, eax
    mov edi, fc_cmd_uptime_opt_help
    call string_equal
    test eax, eax
    jnz .uptime_help
    mov esi, [source_path]
    mov edi, fc_cmd_uptime_short_help
    call string_equal
    test eax, eax
    jnz .uptime_help
    mov esi, [source_path]
    mov edi, fc_cmd_uptime_opt_version
    call string_equal
    test eax, eax
    jnz .uptime_version
    mov esi, [source_path]
    mov edi, fc_cmd_uptime_short_version
    call string_equal
    test eax, eax
    jnz .uptime_version
    mov esi, [source_path]
    mov edi, fc_cmd_uptime_opt_pretty
    call string_equal
    test eax, eax
    jnz .uptime_pretty
    mov esi, [source_path]
    mov edi, fc_cmd_uptime_short_pretty
    call string_equal
    test eax, eax
    jnz .uptime_pretty
    mov esi, [source_path]
    mov edi, fc_cmd_uptime_opt_since
    call string_equal
    test eax, eax
    jnz .uptime_since
    mov esi, [source_path]
    mov edi, fc_cmd_uptime_short_since
    call string_equal
    test eax, eax
    jnz .uptime_since
    mov eax, 2
    jmp exit_process
.uptime_usage:
    mov eax, 2
    jmp exit_process
.uptime_help:
    mov esi, fc_cmd_uptime_help_text
    call write_stdout
    jmp exit_success
.uptime_version:
    mov esi, fc_cmd_uptime_version_text
    call write_stdout
    jmp exit_success
.uptime_since:
    invoke GetSystemTimeAsFileTime, current_file_time
    call [GetTickCount]
    mov ecx, 10000
    mul ecx
    sub dword [current_file_time], eax
    sbb dword [current_file_time + 4], edx
    invoke FileTimeToSystemTime, current_file_time, system_time
    test eax, eax
    jz api_error
    movzx eax, word [system_time]
    call write_u32
    mov esi, uptime_date_separator
    mov edx, 1
    call write_stdout_n
    movzx eax, word [system_time + 2]
    call write_two_digits
    mov esi, uptime_date_separator
    mov edx, 1
    call write_stdout_n
    movzx eax, word [system_time + 6]
    call write_two_digits
    mov esi, uptime_datetime_separator
    mov edx, 1
    call write_stdout_n
    movzx eax, word [system_time + 8]
    call write_two_digits
    mov esi, uptime_colon
    mov edx, 1
    call write_stdout_n
    movzx eax, word [system_time + 10]
    call write_two_digits
    mov esi, uptime_colon
    mov edx, 1
    call write_stdout_n
    movzx eax, word [system_time + 12]
    call write_two_digits
    mov esi, uptime_utc_suffix
    call write_stdout
    mov esi, newline
    mov edx, 2
    call write_stdout_n
    jmp exit_success
.uptime_pretty:
    mov esi, fc_cmd_uptime_up
    call write_stdout
    call uptime_seconds
    call write_u32
    mov esi, fc_cmd_uptime_second_suffix
    call write_stdout
    mov esi, newline
    mov edx, 2
    call write_stdout_n
    jmp exit_success
.uptime_default:
    invoke GetLocalTime, system_time
    mov esi, uptime_clock_prefix
    call write_stdout
    movzx eax, word [system_time + 8]
    call write_two_digits
    mov esi, uptime_colon
    mov edx, 1
    call write_stdout_n
    movzx eax, word [system_time + 10]
    call write_two_digits
    mov esi, uptime_colon
    mov edx, 1
    call write_stdout_n
    movzx eax, word [system_time + 12]
    call write_two_digits
    mov esi, uptime_up_separator
    call write_stdout
    call uptime_seconds
    xor edx, edx
    mov ecx, 3600
    div ecx
    mov [uptime_hours], eax
    mov eax, edx
    xor edx, edx
    mov ecx, 60
    div ecx
    mov [uptime_minutes], eax
    mov eax, [uptime_hours]
    call write_u32
    mov esi, uptime_colon
    call write_stdout_n
    mov eax, [uptime_minutes]
    call write_two_digits
    mov esi, newline
    mov edx, 2
    call write_stdout_n
    jmp exit_success

hostname_command:
    mov dword [computer_name_length], 256
    invoke GetComputerNameA, computer_name_buffer, computer_name_length
    test eax, eax
    jz api_error
    mov esi, computer_name_buffer
    mov eax, [computer_name_length]
    mov edx, eax
    call write_stdout_n
    mov esi, newline
    mov edx, 2
    call write_stdout_n
    jmp exit_success

no_command:
    jmp show_help

usage_error:
    mov esi, usage_text
    call write_stderr
    mov eax, 2
    jmp exit_process

api_error:
    mov esi, api_error_text
    call write_stderr
    mov eax, 1
    jmp exit_process

startup_error:
    mov esi, startup_error_text
    call write_stderr
    mov eax, 2
    jmp exit_process

exit_success:
    xor eax, eax
    jmp exit_process

exit_failure:
    mov eax, 1

exit_process:
    cmp dword [fc32_dispatching], 0
    jne .return_status
    invoke ExitProcess, eax
.return_status:
    ret

; Parse the argument tail into the FC32 handler ABI: EAX=argc, EDX=argv.
; argv[0] is the command name; later slots contain mutable ANSI arguments.
fc32_parse_argv:
    push ebx
    push esi
    push edi
    push ebp
    mov edi, fc32_argv_storage
    mov ebx, 1
    mov dword [fc32_argv], command_buffer
.skip_whitespace:
    mov al, [esi]
    cmp al, ' '
    je .skip_one
    cmp al, 9
    jne .begin_argument
.skip_one:
    inc esi
    jmp .skip_whitespace
.begin_argument:
    test al, al
    jz .finished
    cmp ebx, 256
    jae .overflow
    mov [fc32_argv + ebx * 4], edi
    xor ebp, ebp
.parse_argument:
    mov al, [esi]
    test al, al
    jz .end_argument
    test ebp, ebp
    jnz .parse_special
    cmp al, ' '
    je .end_argument
    cmp al, 9
    je .end_argument
.parse_special:
    cmp al, '\'
    je .backslashes
    cmp al, '"'
    je .quote
    cmp edi, fc32_argv_storage_end
    jae .overflow
    mov [edi], al
    inc edi
    inc esi
    jmp .parse_argument
.backslashes:
    xor ecx, ecx
.count_backslashes:
    cmp byte [esi], '\'
    jne .backslashes_counted
    inc ecx
    inc esi
    jmp .count_backslashes
.backslashes_counted:
    cmp byte [esi], '"'
    jne .emit_backslashes
    mov edx, ecx
    shr edx, 1
.emit_half_backslashes:
    test edx, edx
    jz .before_quote
    cmp edi, fc32_argv_storage_end
    jae .overflow
    mov byte [edi], '\'
    inc edi
    dec edx
    jmp .emit_half_backslashes
.before_quote:
    test cl, 1
    jnz .escaped_quote
    test ebp, ebp
    jz .toggle_quote
    cmp byte [esi + 1], '"'
    jne .toggle_quote
    cmp edi, fc32_argv_storage_end
    jae .overflow
    mov byte [edi], '"'
    inc edi
    add esi, 2
    jmp .parse_argument
.toggle_quote:
    xor ebp, 1
    inc esi
    jmp .parse_argument
.escaped_quote:
    cmp edi, fc32_argv_storage_end
    jae .overflow
    mov byte [edi], '"'
    inc edi
    inc esi
    jmp .parse_argument
.emit_backslashes:
    mov edx, ecx
.emit_backslash:
    test edx, edx
    jz .parse_argument
    cmp edi, fc32_argv_storage_end
    jae .overflow
    mov byte [edi], '\'
    inc edi
    dec edx
    jmp .emit_backslash
.quote:
    test ebp, ebp
    jz .toggle_plain_quote
    cmp byte [esi + 1], '"'
    jne .toggle_plain_quote
    cmp edi, fc32_argv_storage_end
    jae .overflow
    mov byte [edi], '"'
    inc edi
    add esi, 2
    jmp .parse_argument
.toggle_plain_quote:
    xor ebp, 1
    inc esi
    jmp .parse_argument
.end_argument:
    cmp edi, fc32_argv_storage_end
    jae .overflow
    mov byte [edi], 0
    inc edi
    inc ebx
    jmp .skip_whitespace
.finished:
    mov dword [fc32_argv + ebx * 4], 0
    mov [fc32_argc], ebx
    xor eax, eax
    jmp .return
.overflow:
    mov eax, -1
.return:
    pop ebp
    pop edi
    pop esi
    pop ebx
    ret

; Dispatch the selected command through the shared registry's FC32 layout.
fc32_dispatch:
    push ebx
    push esi
    push edi
    push ebp
    mov ebx, fc_basic_registry
    mov ecx, fc_basic_registry_count
.search:
    test ecx, ecx
    jz .unknown
    mov esi, command_buffer
    mov edi, [ebx]
    call string_equal
    test eax, eax
    jnz .found
    add ebx, 8
    dec ecx
    jmp .search
.found:
    mov dword [fc32_dispatching], 1
    mov ebp, [ebx + 4]
    mov edx, fc32_argv
    mov eax, [fc32_argc]
    call ebp
    mov dword [fc32_dispatching], 0
    jmp .return
.unknown:
    mov esi, unknown_command
    call write_stderr
    mov eax, 127
.return:
    pop ebp
    pop edi
    pop esi
    pop ebx
    ret

; Skip spaces and tabs in ESI.
skip_spaces:
    cmp byte [esi], ' '
    je .next
    cmp byte [esi], 9
    jne .done
.next:
    inc esi
    jmp skip_spaces
.done:
    ret

; Compare NUL-terminated strings in ESI and EDI. Return EAX=1 when equal.
string_equal:
.loop:
    mov al, [esi]
    cmp al, [edi]
    jne .no
    test al, al
    jz .yes
    inc esi
    inc edi
    jmp .loop
.yes:
    mov eax, 1
    ret
.no:
    xor eax, eax
    ret

; Return the NUL-terminated string length in EAX.
string_length:
    xor eax, eax
.loop:
    cmp byte [esi + eax], 0
    je .done
    inc eax
    jmp .loop
.done:
    ret

write_stdout:
    call string_length
    mov edx, eax
    jmp write_stdout_n

write_stderr:
    call string_length
    mov edx, eax
    jmp write_stderr_n

write_stderr_n:
    push edx
    push esi
    push dword [stderr_handle]
    call fc32_write_all
    add esp, 12
    ret

; Write all bytes, retrying short writes. cdecl:
; fc32_write_all(handle, buffer, byte_count) -> EAX=0/-1.
fc32_write_all:
    push ebx
    push esi
    push edi
    push ebp
    mov ebx, [esp + 20]
    mov esi, [esp + 24]
    mov edi, [esp + 28]
.write_loop:
    test edi, edi
    jz .write_success
    invoke WriteFile, ebx, esi, edi, bytes_written, 0
    test eax, eax
    jz .write_failed
    mov eax, [bytes_written]
    test eax, eax
    jz .write_failed
    cmp eax, edi
    ja .write_failed
    add esi, eax
    sub edi, eax
    jmp .write_loop
.write_success:
    xor eax, eax
    jmp .write_done
.write_failed:
    mov eax, -1
.write_done:
    pop ebp
    pop edi
    pop esi
    pop ebx
    ret

; Write EDX bytes from ESI to the process standard output handle.
write_stdout_n:
    push edx
    push esi
    push dword [stdout_handle]
    call fc32_write_all
    add esp, 12
    ret

write_u32:
    push ebx
    push edi
    mov edi, number_buffer + 31
    mov byte [edi], 0
    dec edi
    mov ebx, 10
.u32_loop:
    xor edx, edx
    div ebx
    add dl, '0'
    mov [edi], dl
    dec edi
    test eax, eax
    jnz .u32_loop
    lea esi, [edi + 1]
    call write_stdout
    pop edi
    pop ebx
    ret

write_u64:
    push ebx
    push edi
    mov [number_low], eax
    mov [number_high], edx
    mov edi, number_buffer + 31
    mov byte [edi], 0
    dec edi
    mov ebx, 10
.u64_loop:
    mov eax, [number_high]
    xor edx, edx
    div ebx
    mov [number_high], eax
    mov eax, [number_low]
    div ebx
    mov [number_low], eax
    add dl, '0'
    mov [edi], dl
    dec edi
    mov eax, [number_high]
    or eax, [number_low]
    jnz .u64_loop
    lea esi, [edi + 1]
    call write_stdout
    pop edi
    pop ebx
    ret

write_two_digits:
    xor edx, edx
    mov ecx, 10
    div ecx
    add al, '0'
    add dl, '0'
    mov [two_digit_buffer], al
    mov [two_digit_buffer + 1], dl
    mov esi, two_digit_buffer
    mov edx, 2
    jmp write_stdout_n

uptime_seconds:
    call [GetTickCount]
    xor edx, edx
    mov ecx, 1000
    div ecx
    ret

fc32_cmd_help:
    push ebx
    push ebp
    push esi
    mov esi, fc_help_title
    call write_stdout
    mov esi, fc_help_newline
    call write_stdout
    mov esi, fc_help_usage_prefix
    call write_stdout
    mov esi, fc_help_binary
    call write_stdout
    mov esi, fc_help_usage_suffix
    call write_stdout
    mov esi, fc_help_newline
    call write_stdout
    mov esi, fc_help_newline
    call write_stdout
    mov esi, fc_help_commands_heading
    call write_stdout
    mov esi, fc_help_newline
    call write_stdout
    mov ebp, fc_help_catalogue
    mov ebx, fc_help_catalogue_count
.help_loop:
    test ebx, ebx
    jz .help_done
    test dword [ebp + 8], 2
    jz .help_next
    mov esi, [ebp]
    call write_stdout
    mov esi, [ebp]
    call string_length
    mov ecx, 12
    sub ecx, eax
    jbe .help_description
    mov esi, fc_help_spaces
    mov edx, ecx
    call write_stdout_n
.help_description:
    mov esi, [ebp + 4]
    call write_stdout
    mov esi, fc_help_newline
    call write_stdout
.help_next:
    add ebp, 12
    dec ebx
    jmp .help_loop
.help_done:
    mov esi, fc_help_footer
    call write_stdout
    xor eax, eax
    pop esi
    pop ebp
    pop ebx
    ret

fc32_cmd_true = exit_success
fc32_cmd_false = exit_failure
fc32_cmd_hostname = hostname_command
fc32_cmd_echo = echo_command
fc32_cmd_pwd = pwd_command
fc32_cmd_basename = basename_command
fc32_cmd_dirname = dirname_command
fc32_cmd_cat = cat_command
fc32_cmd_head = head_command
fc32_cmd_ls = ls_command
fc32_cmd_mkdir = mkdir_command
fc32_cmd_rmdir = rmdir_command
fc32_cmd_rm = rm_command
fc32_cmd_stat = stat_command
fc32_cmd_touch = touch_command
fc32_cmd_cp = cp_command
fc32_cmd_mv = mv_command
fc32_cmd_uptime = uptime_command

section '.data' data readable writeable
include 'src/commands/path_data.inc'
include 'src/commands/help_data.inc'
stdin_handle dd 0
stdout_handle dd 0
stderr_handle dd 0
file_handle dd 0
find_handle dd 0
source_path dd 0
bytes_read dd 0
bytes_written dd 0
fc32_dispatching dd 0
fc32_argc dd 0
cat_index dd 0
path_index dd 0
path_length dd 0
number_low dd 0
number_high dd 0
uptime_hours dd 0
uptime_minutes dd 0
head_lines_remaining dd 0
computer_name_length dd 256
cat_failed db 0
operation_failed db 0
echo_has_argument db 0
command_buffer rb 256
command_line_buffer rb 32768
fc32_argv rd 257
fc32_argv_storage rb 32768
fc32_argv_storage_end = fc32_argv_storage + 32768
cwd_buffer rb 4096
computer_name_buffer rb 256
io_buffer rb 4096
find_pattern rb 260
find_data rb 320
current_file_time rb 8
system_time rb 16
number_buffer rb 32
two_digit_buffer rb 2
align 4
find_name = find_data + 44

echo_no_newline_option db '-n', 0
dot_path db '.', 0
newline db 13, 10
unknown_command db 'flatcore95: unknown command', 13, 10, 0
usage_text db 'flatcore95: missing or invalid path argument', 13, 10, 0
api_error_text db 'flatcore95: Windows API operation failed', 13, 10, 0
startup_error_text db 'flatcore95: invalid command line', 13, 10, 0
fc_help_title db 'Flatcore - Windows 95/98 x86', 0
fc_help_binary db 'flatcore95.exe', 0
fc_help_newline db 13, 10, 0
fc_help_footer db 0
fc_help_platform_mask dd 2
stat_file_prefix db '  File: ', 0
stat_size_prefix db '  Size: ', 0
stat_bytes_suffix db ' bytes', 13, 10, 0
stat_type_prefix db '  Type: ', 0
stat_type_directory db 'directory', 0
stat_type_file db 'regular file', 0
uptime_clock_prefix db ' ', 0
uptime_colon db ':'
uptime_date_separator db '-'
uptime_datetime_separator db ' '
uptime_utc_suffix db ' UTC', 0
uptime_up_separator db ' up ', 0

section '.idata' import data readable writeable
dd rva kernel32_lookup, 0, 0, rva kernel32_name, rva kernel32_iat
dd 0, 0, 0, 0, 0

kernel32_lookup:
    dd rva import_GetCommandLineA, rva import_GetStdHandle
    dd rva import_GetLastError
    dd rva import_WriteFile, rva import_ReadFile
    dd rva import_CloseHandle, rva import_CreateFileA
    dd rva import_CreateDirectoryA, rva import_RemoveDirectoryA
    dd rva import_DeleteFileA, rva import_CopyFileA
    dd rva import_MoveFileA, rva import_GetCurrentDirectoryA
    dd rva import_GetSystemTimeAsFileTime, rva import_SetFileTime
    dd rva import_FileTimeToSystemTime
    dd rva import_GetComputerNameA, rva import_GetTickCount
    dd rva import_GetLocalTime
    dd rva import_FindFirstFileA, rva import_FindNextFileA
    dd rva import_FindClose, rva import_ExitProcess
    dd 0

kernel32_iat:
GetCommandLineA dd rva import_GetCommandLineA
GetStdHandle dd rva import_GetStdHandle
GetLastError dd rva import_GetLastError
WriteFile dd rva import_WriteFile
ReadFile dd rva import_ReadFile
CloseHandle dd rva import_CloseHandle
CreateFileA dd rva import_CreateFileA
CreateDirectoryA dd rva import_CreateDirectoryA
RemoveDirectoryA dd rva import_RemoveDirectoryA
DeleteFileA dd rva import_DeleteFileA
CopyFileA dd rva import_CopyFileA
MoveFileA dd rva import_MoveFileA
GetCurrentDirectoryA dd rva import_GetCurrentDirectoryA
GetSystemTimeAsFileTime dd rva import_GetSystemTimeAsFileTime
SetFileTime dd rva import_SetFileTime
FileTimeToSystemTime dd rva import_FileTimeToSystemTime
GetComputerNameA dd rva import_GetComputerNameA
GetTickCount dd rva import_GetTickCount
GetLocalTime dd rva import_GetLocalTime
FindFirstFileA dd rva import_FindFirstFileA
FindNextFileA dd rva import_FindNextFileA
FindClose dd rva import_FindClose
ExitProcess dd rva import_ExitProcess
    dd 0

kernel32_name db 'KERNEL32.DLL', 0
align 2
import_GetCommandLineA dw 0
    db 'GetCommandLineA', 0
import_GetStdHandle dw 0
    db 'GetStdHandle', 0
import_GetLastError dw 0
    db 'GetLastError', 0
import_WriteFile dw 0
    db 'WriteFile', 0
import_ReadFile dw 0
    db 'ReadFile', 0
import_CloseHandle dw 0
    db 'CloseHandle', 0
import_CreateFileA dw 0
    db 'CreateFileA', 0
import_CreateDirectoryA dw 0
    db 'CreateDirectoryA', 0
import_RemoveDirectoryA dw 0
    db 'RemoveDirectoryA', 0
import_DeleteFileA dw 0
    db 'DeleteFileA', 0
import_CopyFileA dw 0
    db 'CopyFileA', 0
import_MoveFileA dw 0
    db 'MoveFileA', 0
import_GetCurrentDirectoryA dw 0
    db 'GetCurrentDirectoryA', 0
import_GetSystemTimeAsFileTime dw 0
    db 'GetSystemTimeAsFileTime', 0
import_SetFileTime dw 0
    db 'SetFileTime', 0
import_FileTimeToSystemTime dw 0
    db 'FileTimeToSystemTime', 0
import_GetComputerNameA dw 0
    db 'GetComputerNameA', 0
import_GetTickCount dw 0
    db 'GetTickCount', 0
import_GetLocalTime dw 0
    db 'GetLocalTime', 0
import_FindFirstFileA dw 0
    db 'FindFirstFileA', 0
import_FindNextFileA dw 0
    db 'FindNextFileA', 0
import_FindClose dw 0
    db 'FindClose', 0
import_ExitProcess dw 0
    db 'ExitProcess', 0
