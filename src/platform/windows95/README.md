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
paths and console text therefore use the active Windows ANSI code page. It
uses 32-bit entries from the shared command registry and help catalogue, with
x86-specific command handlers; it cannot execute code using the FC64 ABI.

Windows-only `hostname` is provided by the x86 backend.
