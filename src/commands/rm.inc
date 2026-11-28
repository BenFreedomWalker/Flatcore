; Shared FC64 rm implementation.
; rm [-dfRv] [--] FILE...
; Recursive traversal uses one independent iterator per active directory.

fc_cmd_rm_write:
    mov rcx, os_write
    jmp fc_write_all

; Print "rm: removed 'PATH'\n". RDI=path.
fc_cmd_rm_verbose:
    push rbx
    push r12
    sub rsp, 8
    mov r12, rdi
    mov rdi, [os_stdout]
    mov rsi, fc_cmd_rm_verbose_prefix
    mov edx, fc_cmd_rm_verbose_prefix_length
    call fc_cmd_rm_write
    test rax, rax
    jnz .verbose_done
    mov rdi, r12
    call fc_strlen
    mov rbx, rax
    mov rdi, [os_stdout]
    mov rsi, r12
    mov rdx, rbx
    call fc_cmd_rm_write
    test rax, rax
    jnz .verbose_done
    mov rdi, [os_stdout]
    mov rsi, fc_cmd_rm_quote_newline
    mov edx, 2
    call fc_cmd_rm_write
.verbose_done:
    add rsp, 8
    pop r12
    pop rbx
    ret

; Remove one file, symbolic link, or (with -d) empty directory.
; RDI=path; RAX=0 success/-1 failure.
fc_cmd_rm_one:
    push rbx
    push r12
    sub rsp, 8
    mov r12, rdi
    mov rdi, r12
    mov rsi, fc_cmd_rm_info
    call os_stat
    test rax, rax
    jnz .stat_failed

    cmp dword [fc_cmd_rm_info + 36], FC_TYPE_DIRECTORY
    jne .remove_file
    test qword [fc_cmd_rm_flags], 8
    jz .one_empty_directory
    mov rdi, r12
    call fc_cmd_rm_recursive
    test rax, rax
    jnz .one_failed
    xor eax, eax
    jmp .one_done
.one_empty_directory:
    test qword [fc_cmd_rm_flags], 2
    jz .one_failed
    mov rdi, r12
    call os_rmdir
    test rax, rax
    jnz .one_failed
    jmp .removed

.remove_file:
    mov rdi, r12
    call os_unlink
    test rax, rax
    jnz .one_failed

.removed:
    test qword [fc_cmd_rm_flags], 4
    jz .one_success
    mov rdi, r12
    call fc_cmd_rm_verbose
    test rax, rax
    jnz .one_failed
.one_success:
    xor eax, eax
    jmp .one_done

.stat_failed:
    test qword [fc_cmd_rm_flags], 1
    jz .one_failed
    cmp dword [os_error_code], FC_ERR_NOT_FOUND
    jne .one_failed
    xor eax, eax
    jmp .one_done
.one_failed:
    mov eax, -1
.one_done:
    add rsp, 8
    pop r12
    pop rbx
    ret

; Temporary recursive-rm stage diagnostic.
fc_cmd_rm_recursive_debug:
    mov rdi, [os_stderr]
    jmp fc_cmd_rm_write

; Recursively remove a directory without following symbolic links.
; RDI=directory path; RAX=0 success/-1 failure.
; Each stack frame owns its path, metadata, and entry-name buffers. The
; backend iterator pool limits live recursion to eight directory levels.
fc_cmd_rm_recursive:
    push rdi
    push rsi
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 9408
    mov r12, rdi
    mov rdi, r12
    call fc_strlen
    cmp rax, 8191
    ja .recursive_failed
    mov [rsp + 9360], rax
    lea rdi, [rsp + 64]
    mov rsi, r12
    lea rcx, [rax + 1]
    rep movsb

    lea rdi, [rsp + 64]
    lea rsi, [rsp + 9352]
    call os_dir_open
    test rax, rax
    jz .recursive_open_ok
    mov rsi, fc_cmd_rm_debug_open
    mov edx, fc_cmd_rm_debug_open_length
    call fc_cmd_rm_recursive_debug
    jmp .recursive_failed
.recursive_open_ok:

.recursive_next:
    mov rdi, [rsp + 9352]
    lea rsi, [rsp + 8256]
    lea rdx, [rsp + 8320]
    mov ecx, 1024
    lea r8, [rsp + 9344]
    call os_dir_next
    test rax, rax
    jns .recursive_next_ok
    mov rsi, fc_cmd_rm_debug_next
    mov edx, fc_cmd_rm_debug_next_length
    call fc_cmd_rm_recursive_debug
    jmp .recursive_close_failed
.recursive_next_ok:
    jz .recursive_end

    ; Ignore the iterator's synthetic current/parent entries.
    cmp qword [rsp + 9344], 1
    jne .recursive_check_parent
    cmp byte [rsp + 8320], '.'
    je .recursive_next
.recursive_check_parent:
    cmp qword [rsp + 9344], 2
    jne .recursive_build_path
    cmp word [rsp + 8320], '.'
    jne .recursive_build_path
    cmp byte [rsp + 8322], '.'
    je .recursive_next

.recursive_build_path:
    mov rbx, [rsp + 9360]
    lea r13, [rsp + 64]
    xor r14d, r14d
    test rbx, rbx
    jz .recursive_append_name
    mov al, [r13 + rbx - 1]
    cmp al, '/'
    je .recursive_append_name
    cmp al, '\'
    je .recursive_append_name
    mov r14d, 1
.recursive_append_name:
    mov rax, rbx
    add rax, r14
    add rax, [rsp + 9344]
    cmp rax, 8191
    ja .recursive_close_failed
    lea rdi, [r13 + rbx]
    test r14d, r14d
    jz .recursive_copy_name
    mov byte [rdi], '/'
    inc rdi
.recursive_copy_name:
    lea rsi, [rsp + 8320]
    mov rcx, [rsp + 9344]
    rep movsb
    mov byte [rdi], 0

    lea rdi, [rsp + 64]
    lea rsi, [rsp + 8256]
    call os_stat
    test rax, rax
    jnz .recursive_close_failed
    cmp dword [rsp + 8292], FC_TYPE_DIRECTORY
    jne .recursive_remove_leaf

    lea rdi, [rsp + 64]
    call fc_cmd_rm_recursive
    test rax, rax
    jnz .recursive_close_failed
    jmp .recursive_next

.recursive_remove_leaf:
    lea rdi, [rsp + 64]
    call os_unlink
    test rax, rax
    jnz .recursive_close_failed
    test qword [fc_cmd_rm_flags], 4
    jz .recursive_next
    lea rdi, [rsp + 64]
    call fc_cmd_rm_verbose
    test rax, rax
    jnz .recursive_close_failed
    jmp .recursive_next

.recursive_end:
    mov rdi, [rsp + 9352]
    call os_dir_close
    test rax, rax
    jz .recursive_close_ok
    mov rsi, fc_cmd_rm_debug_close
    mov edx, fc_cmd_rm_debug_close_length
    call fc_cmd_rm_recursive_debug
    jmp .recursive_failed
.recursive_close_ok:
    lea rdi, [rsp + 64]
    call os_rmdir
    test rax, rax
    jz .recursive_rmdir_ok
    mov rsi, fc_cmd_rm_debug_rmdir
    mov edx, fc_cmd_rm_debug_rmdir_length
    call fc_cmd_rm_recursive_debug
    jmp .recursive_failed
.recursive_rmdir_ok:
    test qword [fc_cmd_rm_flags], 4
    jz .recursive_success
    lea rdi, [rsp + 64]
    call fc_cmd_rm_verbose
    test rax, rax
    jnz .recursive_failed
.recursive_success:
    xor eax, eax
    jmp .recursive_return

.recursive_close_failed:
    mov rdi, [rsp + 9352]
    call os_dir_close
.recursive_failed:
    mov eax, -1
.recursive_return:
    add rsp, 9408
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rsi
    pop rdi
    ret

; rm [-dfRv] [--] FILE...
fc_cmd_rm:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov r12, rdi
    mov r13, rsi
    mov r14, 1
    mov qword [fc_cmd_rm_flags], 0
    xor r15d, r15d

.parse:
    cmp r14, r12
    jae .parsed
    mov rsi, [r13 + r14 * 8]
    test r15d, r15d
    jnz .parsed
    cmp byte [rsi], '-'
    jne .parsed
    cmp byte [rsi + 1], 0
    je .parsed
    cmp byte [rsi + 1], '-'
    jne .short_options
    cmp byte [rsi + 2], 0
    je .end_options
    mov rdi, fc_cmd_rm_opt_force
    call fc_streq
    test eax, eax
    jnz .set_force
    mov rsi, [r13 + r14 * 8]
    mov rdi, fc_cmd_rm_opt_dir
    call fc_streq
    test eax, eax
    jnz .set_dir
    mov rsi, [r13 + r14 * 8]
    mov rdi, fc_cmd_rm_opt_verbose
    call fc_streq
    test eax, eax
    jnz .set_verbose
    mov rsi, [r13 + r14 * 8]
    mov rdi, fc_cmd_rm_opt_recursive
    call fc_streq
    test eax, eax
    jnz .set_recursive
    mov rsi, [r13 + r14 * 8]
    mov rdi, fc_cmd_rm_opt_help
    call fc_streq
    test eax, eax
    jnz .help
    mov rsi, [r13 + r14 * 8]
    mov rdi, fc_cmd_rm_opt_version
    call fc_streq
    test eax, eax
    jnz .version
    jmp .bad_option

.set_force:
    or qword [fc_cmd_rm_flags], 1
    inc r14
    jmp .parse
.set_dir:
    or qword [fc_cmd_rm_flags], 2
    inc r14
    jmp .parse
.set_verbose:
    or qword [fc_cmd_rm_flags], 4
    inc r14
    jmp .parse
.set_recursive:
    or qword [fc_cmd_rm_flags], 8
    inc r14
    jmp .parse
.end_options:
    mov r15d, 1
    inc r14
    jmp .parse

.short_options:
    inc rsi
.short_loop:
    mov al, [rsi]
    test al, al
    jz .short_done
    cmp al, 'f'
    je .short_force
    cmp al, 'd'
    je .short_dir
    cmp al, 'v'
    je .short_verbose
    cmp al, 'r'
    je .short_recursive
    cmp al, 'R'
    je .short_recursive
    jmp .bad_option
.short_force:
    or qword [fc_cmd_rm_flags], 1
    inc rsi
    jmp .short_loop
.short_dir:
    or qword [fc_cmd_rm_flags], 2
    inc rsi
    jmp .short_loop
.short_verbose:
    or qword [fc_cmd_rm_flags], 4
    inc rsi
    jmp .short_loop
.short_recursive:
    or qword [fc_cmd_rm_flags], 8
    inc rsi
    jmp .short_loop
.short_done:
    inc r14
    jmp .parse

.help:
    mov rdi, [os_stdout]
    mov rsi, fc_cmd_rm_help_text
    mov edx, fc_cmd_rm_help_length
    call fc_cmd_rm_write
    xor eax, eax
    jmp .return
.version:
    mov rdi, [os_stdout]
    mov rsi, fc_cmd_rm_version_text
    mov edx, fc_cmd_rm_version_length
    call fc_cmd_rm_write
    xor eax, eax
    jmp .return
.bad_option:
    mov rdi, [os_stderr]
    mov rsi, fc_cmd_rm_bad_option_text
    mov edx, fc_cmd_rm_bad_option_length
    call fc_cmd_rm_write
    mov eax, 2
    jmp .return
.usage:
    mov rdi, [os_stderr]
    mov rsi, fc_cmd_rm_usage_text
    mov edx, fc_cmd_rm_usage_length
    call fc_cmd_rm_write
    mov eax, 2
    jmp .return

.parsed:
    cmp r14, r12
    jae .usage
    xor ebx, ebx
.operand_loop:
    cmp r14, r12
    jae .operands_done
    mov rdi, [r13 + r14 * 8]
    call fc_cmd_rm_one
    test eax, eax
    jz .operand_next
    mov ebx, 1
    mov rdi, [os_stderr]
    mov rsi, fc_cmd_rm_error_prefix
    mov edx, fc_cmd_rm_error_prefix_length
    call fc_cmd_rm_write
    mov rdi, [r13 + r14 * 8]
    call fc_strlen
    mov rdx, rax
    mov rdi, [os_stderr]
    mov rsi, [r13 + r14 * 8]
    call fc_cmd_rm_write
    mov rdi, [os_stderr]
    mov rsi, fc_cmd_rm_error_suffix
    mov edx, fc_cmd_rm_error_suffix_length
    call fc_cmd_rm_write
.operand_next:
    inc r14
    jmp .operand_loop
.operands_done:
    mov eax, ebx
.return:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
