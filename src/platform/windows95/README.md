# Windows 95/98 target

Build the native 32-bit executable with:

```sh
make build-windows95
```

The output is `build/flatcore95.exe`. The target has no external FASM include
dependency. It can be cross-assembled on Linux; run `make test-windows95` on
Windows to run its focused smoke tests.

This target uses PE32/x86 and ANSI Kernel32 APIs available on Windows 95/98;
it does not import Unicode APIs or APIs added in later Windows releases. File
paths and console text therefore use the active Windows ANSI code page. The
current shared runtime has an FC64-only calling convention, so this is a
separate initial 32-bit command implementation rather than a build of the
shared FC64 command modules.

Commands currently supported: `help`, `echo`, `true`, `false`, `pwd`, `ls`,
`cat`, `mkdir`, `rmdir`, `rm`, `cp`, `mv`, and `touch`.
