#!/usr/bin/env python3
"""Cross-platform smoke tests for the Flatcore executable.

Uses only the Python standard library. Run with:
    python tests/smoke.py [path/to/flatcore[.exe]]
"""
from __future__ import annotations

import os
import subprocess
import sys
import tempfile
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
DEFAULT_BINARY = ROOT / "build" / ("flatcore.exe" if os.name == "nt" else "flatcore")
BINARY = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else DEFAULT_BINARY
CHECKS = 0


def fail(message: str, result: subprocess.CompletedProcess[str] | None = None) -> None:
    print(f"FAIL: {message}", file=sys.stderr)
    if result is not None:
        if result.stdout:
            print(f"stdout: {result.stdout}", file=sys.stderr)
        if result.stderr:
            print(f"stderr: {result.stderr}", file=sys.stderr)
        print(f"exit code: {result.returncode}", file=sys.stderr)
    raise SystemExit(1)


def run(*args: str, cwd: Path, input_data: bytes | None = None) -> subprocess.CompletedProcess[str]:
    try:
        return subprocess.run(
            [str(BINARY), *args],
            cwd=cwd,
            input=input_data,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=input_data is None,
            check=False,
        )
    except OSError as exc:
        fail(f"could not execute {BINARY}: {exc}")
        raise AssertionError("unreachable")


def succeeds(label: str, *args: str, cwd: Path) -> subprocess.CompletedProcess[str]:
    global CHECKS
    result = run(*args, cwd=cwd)
    CHECKS += 1
    if result.returncode != 0:
        fail(label, result)
    return result


def fails(label: str, *args: str, cwd: Path) -> subprocess.CompletedProcess[str]:
    global CHECKS
    result = run(*args, cwd=cwd)
    CHECKS += 1
    if result.returncode == 0:
        fail(f"{label}: command unexpectedly succeeded", result)
    return result


def equal(label: str, actual: object, expected: object) -> None:
    global CHECKS
    CHECKS += 1
    if actual != expected:
        fail(f"{label}: expected {expected!r}, got {actual!r}")


def contains(label: str, actual: str, expected: str) -> None:
    global CHECKS
    CHECKS += 1
    if expected not in actual:
        fail(f"{label}: expected output to contain {expected!r}, got {actual!r}")


def absent(label: str, path: Path) -> None:
    global CHECKS
    CHECKS += 1
    if path.exists() or path.is_symlink():
        fail(f"{label}: path still exists: {path}")


def run_platform_tests() -> None:
    """Build and run the platform-specific runtime/backend self-tests."""
    import shutil

    windows = os.name == "nt"
    runtime_source = ROOT / "tests" / ("runtime-windows.asm" if windows else "runtime-linux.asm")
    runtime_binary = ROOT / "build" / ("runtime-selftest.exe" if windows else "runtime-selftest")
    fasm = os.environ.get("FASM", "fasm")
    fasm_path = shutil.which(fasm)
    if fasm_path is None:
        fail(f"FASM assembler not found: {fasm}")

    env = os.environ.copy()
    if windows:
        include_dir = os.environ.get("FASM_INCLUDE")
        if not include_dir:
            include_dir = str(Path(fasm_path).resolve().parent / "include")
        include_path = Path(include_dir)
        if not (include_path / "win64a.inc").is_file():
            fail(f"FASM Windows include file not found: {include_path / 'win64a.inc'}")
        env["INCLUDE"] = str(include_path)

    assembled = subprocess.run(
        [fasm, str(runtime_source), str(runtime_binary)],
        cwd=ROOT, env=env, text=True,
        stdout=subprocess.PIPE, stderr=subprocess.STDOUT, check=False,
    )
    if assembled.returncode != 0:
        fail("runtime/backend self-test assembly failed", assembled)

    runtime = subprocess.run(
        [str(runtime_binary)], cwd=ROOT, env=env,
        stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, check=False,
    )
    if runtime.returncode != 0:
        fail("runtime/backend self-tests failed", runtime)
    print("Flatcore shared runtime and platform backend tests passed.")

    # Keep the broader legacy command smoke coverage active while it is
    # progressively consolidated into this Python runner.
    if windows:
        smoke_script = ROOT / "tests" / "windows-smoke.bat"
        command = ["cmd.exe", "/d", "/c", "call", str(smoke_script)]
    else:
        smoke_script = ROOT / "tests" / "smoke.sh"
        command = ["bash", str(smoke_script), str(ROOT / "build")]
    legacy = subprocess.run(
        command, cwd=ROOT, env=env,
        stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, check=False,
    )
    if legacy.returncode != 0:
        fail("platform command smoke tests failed", legacy)
    print("Flatcore platform command smoke tests passed.")


def main() -> int:
    if not BINARY.is_file():
        fail(f"Flatcore executable not found: {BINARY}")

    run_platform_tests()

    with tempfile.TemporaryDirectory(prefix="flatcore-smoke-") as temp:
        work = Path(temp)

        # Dispatch, exit status, output, and basic command metadata.
        succeeds("help dispatch", "help", cwd=work)
        succeeds("true exit status", "true", cwd=work)
        fails("false exit status", "false", cwd=work)
        equal("echo output", succeeds("echo", "echo", "Flatcore smoke test", cwd=work).stdout,
              "Flatcore smoke test\n")
        equal("echo -n output", succeeds("echo -n", "echo", "-n", "Flatcore smoke test", cwd=work).stdout,
              "Flatcore smoke test")
        contains("uptime help", succeeds("uptime help", "uptime", "--help", cwd=work).stdout,
                 "Usage: uptime")
        equal("uptime version", succeeds("uptime version", "uptime", "--version", cwd=work).stdout,
              "Flatcore uptime 0.1\n")

        # Path handling.
        equal("basename", succeeds("basename", "basename", "folder/file.txt", cwd=work).stdout,
              "file.txt\n")
        equal("dirname", succeeds("dirname", "dirname", "folder/file.txt", cwd=work).stdout,
              "folder\n")
        equal("basename root", succeeds("basename root", "basename", "/", cwd=work).stdout,
              "/\n")
        equal("dirname relative", succeeds("dirname relative", "dirname", "file.txt", cwd=work).stdout,
              ".\n")

        # Directory creation and idempotent -p behavior.
        succeeds("mkdir", "mkdir", "tree", cwd=work)
        succeeds("mkdir recursive", "mkdir", "-p", "tree/one/two", cwd=work)
        succeeds("mkdir existing parents", "mkdir", "-p", "tree/one/two", cwd=work)
        if not (work / "tree" / "one" / "two").is_dir():
            fail("mkdir did not create the requested directory tree")

        # File creation, copying, moving, and byte-preserving cat.
        succeeds("touch", "touch", "source.bin", cwd=work)
        payload = b"Flatcore binary smoke test\nsecond line\n"
        (work / "source.bin").write_bytes(payload)
        succeeds("cp", "cp", "source.bin", "copy.bin", cwd=work)
        equal("cp contents", (work / "copy.bin").read_bytes(), payload)
        succeeds("mv", "mv", "copy.bin", "moved.bin", cwd=work)
        absent("mv source", work / "copy.bin")
        equal("mv contents", (work / "moved.bin").read_bytes(), payload)

        cat = run("cat", "source.bin", "moved.bin", cwd=work)
        CHECKS_LOCAL = cat.returncode == 0 and cat.stdout.encode() == payload + payload
        global CHECKS
        CHECKS += 1
        if not CHECKS_LOCAL:
            fail("cat did not concatenate file contents", cat)

        # Listing and metadata.
        listing = succeeds("ls", "ls", "tree", cwd=work).stdout
        contains("ls visible directory entry", listing, "one")
        metadata = succeeds("stat", "stat", "source.bin", cwd=work).stdout
        contains("stat regular file type", metadata, "regular file")
        contains("stat file size", metadata, str(len(payload)))

        # Expected failures must remain failures and must not destroy data.
        fails("cp identical paths", "cp", "source.bin", "source.bin", cwd=work)
        fails("stat missing path", "stat", "missing-file", cwd=work)
        fails("rmdir non-empty directory", "rmdir", "tree", cwd=work)
        equal("source survives failed operations", (work / "source.bin").read_bytes(), payload)

        # Recursive removal and ordinary directory removal.
        succeeds("rm recursive tree", "rm", "-r", "tree", cwd=work)
        absent("rm recursive result", work / "tree")
        succeeds("rm files", "rm", "source.bin", "moved.bin", cwd=work)
        absent("rm source", work / "source.bin")
        absent("rm moved file", work / "moved.bin")
        succeeds("mkdir empty directory", "mkdir", "empty-dir", cwd=work)
        succeeds("rmdir empty directory", "rmdir", "empty-dir", cwd=work)
        absent("rmdir result", work / "empty-dir")

    print(f"Flatcore shared Python smoke tests passed ({CHECKS} checks).")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
