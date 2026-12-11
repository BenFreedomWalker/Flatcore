; Minimal native Windows 95/98 backend.
; This is PE32/x86 and intentionally uses only ANSI Kernel32 APIs available
; on Windows 95. The shared runtime currently requires the FC64 ABI, so this
; target has a separate 32-bit entry point and command dispatcher.

macro invoke function,[argument]
{
    reverse
        push argument
    common
    call [function]
}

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
    mov [arguments], esi

    mov esi, command_buffer
    mov edi, help_name
    call string_equal
    test eax, eax
    jnz show_help
    mov esi, command_buffer
    mov edi, echo_name
    call string_equal
    test eax, eax
    jnz echo_command
    mov esi, command_buffer
    mov edi, true_name
    call string_equal
    test eax, eax
    jnz exit_success
    mov esi, command_buffer
    mov edi, false_name
    call string_equal
    test eax, eax
    jnz exit_failure
    mov esi, command_buffer
    mov edi, pwd_name
    call string_equal
    test eax, eax
    jnz pwd_command
    mov esi, command_buffer
    mov edi, cat_name
    call string_equal
    test eax, eax
    jnz cat_command
    mov esi, command_buffer
    mov edi, ls_name
    call string_equal
    test eax, eax
    jnz ls_command
    mov esi, command_buffer
    mov edi, mkdir_name
    call string_equal
    test eax, eax
    jnz mkdir_command
    mov esi, command_buffer
    mov edi, rmdir_name
    call string_equal
    test eax, eax
    jnz rmdir_command
    mov esi, command_buffer
    mov edi, rm_name
    call string_equal
    test eax, eax
    jnz rm_command
    mov esi, command_buffer
    mov edi, cp_name
    call string_equal
    test eax, eax
    jnz cp_command
    mov esi, command_buffer
    mov edi, mv_name
    call string_equal
    test eax, eax
    jnz mv_command
    mov esi, command_buffer
    mov edi, touch_name
    call string_equal
    test eax, eax
    jnz touch_command

    mov esi, unknown_command
    call write_stderr
    mov eax, 127
    jmp exit_process

show_help:
    mov esi, help_text
    call write_stdout
    jmp exit_success

echo_command:
    mov esi, [arguments]
    call string_length
    mov edx, eax
    mov esi, [arguments]
    call write_stdout_n
    mov esi, newline
    mov edx, 2
    call write_stdout_n
    jmp exit_success

pwd_command:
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
    call next_argument
    test eax, eax
    jz usage_error
    invoke CreateDirectoryA, eax, 0
    test eax, eax
    jz api_error
    jmp exit_success

rmdir_command:
    call next_argument
    test eax, eax
    jz usage_error
    invoke RemoveDirectoryA, eax
    test eax, eax
    jz api_error
    jmp exit_success

rm_command:
    call next_argument
    test eax, eax
    jz usage_error
    invoke DeleteFileA, eax
    test eax, eax
    jz api_error
    jmp exit_success

touch_command:
    call next_argument
    test eax, eax
    jz usage_error
    invoke CreateFileA, eax, 40000000h, 0, 0, 4, 80h, 0
    cmp eax, -1
    je api_error
    mov [file_handle], eax
    invoke GetSystemTimeAsFileTime, current_file_time
    invoke SetFileTime, [file_handle], 0, 0, current_file_time
    test eax, eax
    jz .touch_error
    invoke CloseHandle, [file_handle]
    jmp exit_success
.touch_error:
    invoke CloseHandle, [file_handle]
    jmp api_error

cat_command:
    call next_argument
    test eax, eax
    jz usage_error
    invoke CreateFileA, eax, 80000000h, 1, 0, 3, 80h, 0
    cmp eax, -1
    je api_error
    mov [file_handle], eax
.cat_read:
    invoke ReadFile, [file_handle], io_buffer, 4096, bytes_read, 0
    test eax, eax
    jz .cat_close_error
    mov edx, [bytes_read]
    test edx, edx
    jz .cat_done
    mov esi, io_buffer
    call write_stdout_n
    jmp .cat_read
.cat_close_error:
    invoke CloseHandle, [file_handle]
    jmp api_error
.cat_done:
    invoke CloseHandle, [file_handle]
    jmp exit_success

cp_command:
    call next_argument
    test eax, eax
    jz usage_error
    mov [source_path], eax
    call next_argument
    test eax, eax
    jz usage_error
    invoke CopyFileA, [source_path], eax, 0
    test eax, eax
    jz api_error
    jmp exit_success

mv_command:
    call next_argument
    test eax, eax
    jz usage_error
    mov [source_path], eax
    call next_argument
    test eax, eax
    jz usage_error
    invoke MoveFileA, [source_path], eax
    test eax, eax
    jz api_error
    jmp exit_success

ls_command:
    call next_argument
    test eax, eax
    jnz .ls_use_path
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
    invoke ExitProcess, eax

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

; Return next argument in EAX, or zero when absent. Quoted paths are unwrapped.
next_argument:
    mov esi, [arguments]
    call skip_spaces
    cmp byte [esi], 0
    je .missing
    cmp byte [esi], '"'
    jne .plain
    inc esi
    mov eax, esi
    mov edi, esi
.quoted:
    mov dl, [esi]
    test dl, dl
    jz .finish_quoted
    cmp dl, '"'
    je .quoted_end
    mov [edi], dl
    inc esi
    inc edi
    jmp .quoted
.quoted_end:
    inc esi
.finish_quoted:
    mov byte [edi], 0
    mov [arguments], esi
    ret
.plain:
    mov eax, esi
.plain_scan:
    mov dl, [esi]
    test dl, dl
    jz .plain_done
    cmp dl, ' '
    je .plain_end
    cmp dl, 9
    je .plain_end
    inc esi
    jmp .plain_scan
.plain_end:
    mov byte [esi], 0
    inc esi
.plain_done:
    mov [arguments], esi
    ret
.missing:
    xor eax, eax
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
    invoke WriteFile, [stderr_handle], esi, edx, bytes_written, 0
    ret

; Write EDX bytes from ESI to the process standard output handle.
write_stdout_n:
    test edx, edx
    jz .done
    invoke WriteFile, [stdout_handle], esi, edx, bytes_written, 0
.done:
    ret

section '.data' data readable writeable
stdin_handle dd 0
stdout_handle dd 0
stderr_handle dd 0
file_handle dd 0
find_handle dd 0
source_path dd 0
bytes_read dd 0
bytes_written dd 0
arguments dd 0
command_buffer rb 256
command_line_buffer rb 32768
cwd_buffer rb 4096
io_buffer rb 4096
find_pattern rb 260
find_data rb 320
current_file_time rb 8
align 4
find_name = find_data + 44

help_name db 'help', 0
echo_name db 'echo', 0
true_name db 'true', 0
false_name db 'false', 0
pwd_name db 'pwd', 0
cat_name db 'cat', 0
ls_name db 'ls', 0
mkdir_name db 'mkdir', 0
rmdir_name db 'rmdir', 0
rm_name db 'rm', 0
cp_name db 'cp', 0
mv_name db 'mv', 0
touch_name db 'touch', 0
dot_path db '.', 0
newline db 13, 10
help_text db 'Flatcore for Windows 95/98', 13, 10
         db 'Commands: help echo true false pwd ls cat mkdir rmdir rm cp mv touch', 13, 10, 0
unknown_command db 'flatcore95: unknown command', 13, 10, 0
usage_text db 'flatcore95: missing or invalid path argument', 13, 10, 0
api_error_text db 'flatcore95: Windows API operation failed', 13, 10, 0
startup_error_text db 'flatcore95: invalid command line', 13, 10, 0

section '.idata' import data readable writeable
dd rva kernel32_lookup, 0, 0, rva kernel32_name, rva kernel32_iat
dd 0, 0, 0, 0, 0

kernel32_lookup:
    dd rva import_GetCommandLineA, rva import_GetStdHandle
    dd rva import_WriteFile, rva import_ReadFile
    dd rva import_CloseHandle, rva import_CreateFileA
    dd rva import_CreateDirectoryA, rva import_RemoveDirectoryA
    dd rva import_DeleteFileA, rva import_CopyFileA
    dd rva import_MoveFileA, rva import_GetCurrentDirectoryA
    dd rva import_GetSystemTimeAsFileTime, rva import_SetFileTime
    dd rva import_FindFirstFileA, rva import_FindNextFileA
    dd rva import_FindClose, rva import_ExitProcess
    dd 0

kernel32_iat:
GetCommandLineA dd rva import_GetCommandLineA
GetStdHandle dd rva import_GetStdHandle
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
import_FindFirstFileA dw 0
    db 'FindFirstFileA', 0
import_FindNextFileA dw 0
    db 'FindNextFileA', 0
import_FindClose dw 0
    db 'FindClose', 0
import_ExitProcess dw 0
    db 'ExitProcess', 0
