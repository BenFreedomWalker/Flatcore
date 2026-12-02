#!/usr/bin/env python3
"""Single-file cross-platform Flatcore runtime, backend, and command tests."""
from __future__ import annotations
import ctypes
import os
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
BINARY = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else ROOT / "build" / ("flatcore.exe" if os.name == "nt" else "flatcore")
WINDOWS = os.name == "nt"
CHECKS = 0

def fail(message, result=None):
    print("FAIL:", message, file=sys.stderr)
    if result:
        print("stdout:", result.stdout, file=sys.stderr)
        print("stderr:", result.stderr, file=sys.stderr)
        print("exit:", result.returncode, file=sys.stderr)
    raise SystemExit(1)

def check(label, condition):
    global CHECKS
    CHECKS += 1
    if not condition:
        fail(label)

def invoke(*args, cwd, ok=True):
    global CHECKS
    try:
        result = subprocess.run([str(BINARY), *map(str, args)], cwd=cwd,
            stdout=subprocess.PIPE, stderr=subprocess.PIPE, check=False)
    except OSError as exc:
        fail(f"could not execute {BINARY}: {exc}")
    CHECKS += 1
    if (result.returncode == 0) != ok:
        fail(f"{' '.join(map(str,args))}: expected {'success' if ok else 'failure'}", result)
    return result

def out(*args, cwd):
    return invoke(*args, cwd=cwd).stdout

def put(root, name, data=b"x"):
    p = root / name
    p.parent.mkdir(parents=True, exist_ok=True)
    p.write_bytes(data.encode() if isinstance(data, str) else data)
    return p

def platform_tests():
    fasm = os.environ.get("FASM", "fasm")
    path = shutil.which(fasm)
    if not path:
        fail(f"FASM not found: {fasm}")
    env = os.environ.copy()
    if WINDOWS:
        inc = Path(os.environ.get("FASM_INCLUDE") or (str(Path(path).resolve().parent / "include")))
        if not (inc / "win64a.inc").is_file():
            fail(f"win64a.inc not found in {inc}")
        cygpath = shutil.which("cygpath")
        env["INCLUDE"] = subprocess.check_output([cygpath, "-w", str(inc)], text=True).strip() if cygpath else str(inc)
    src = ROOT / "tests" / ("runtime-windows.asm" if WINDOWS else "runtime-linux.asm")
    exe = ROOT / "build" / ("runtime-selftest.exe" if WINDOWS else "runtime-selftest")
    assembled = subprocess.run([fasm, str(src), str(exe)], cwd=ROOT, env=env,
        stdout=subprocess.PIPE, stderr=subprocess.STDOUT, check=False)
    if assembled.returncode:
        fail("runtime/backend assembly failed", assembled)
    tested = subprocess.run([str(exe)], cwd=ROOT, env=env,
        stdout=subprocess.PIPE, stderr=subprocess.PIPE, check=False)
    if tested.returncode:
        fail("runtime/backend self-tests failed", tested)
    print("Flatcore runtime and platform backend tests passed.")

def command_tests():
    with tempfile.TemporaryDirectory(prefix="flatcore-smoke-") as tmp:
        w = Path(tmp)
        help_output = invoke("help", cwd=w).stdout
        available = set(re.findall(rb"^([a-z][a-z0-9_-]*)\s{2,}", help_output, re.M))
        def has_command(name): return name.encode() in available
        def c(*a, ok=True): return invoke(*a, cwd=w, ok=ok)
        def o(*a): return out(*a, cwd=w)
        def absent(name): check(f"{name} should be absent", not (w/name).exists() and not (w/name).is_symlink())

        c("true"); c("false", ok=False)
        check("echo", o("echo","Flatcore smoke test") == b"Flatcore smoke test\n")
        check("echo -n", o("echo","-n","Flatcore smoke test") == b"Flatcore smoke test")
        check("uptime help", o("uptime","--help").startswith(b"Usage: uptime [options]"))
        check("uptime version", o("uptime","--version").strip() == b"Flatcore uptime 0.1")
        check("uptime pretty", o("uptime","-p").startswith(b"up "))
        check("uptime since", b"UTC" in o("uptime","--since"))
        check("uptime format", bool(re.match(rb"^ \d{2}:\d{2}:\d{2} up \d+:\d{2}$",o("uptime").strip(b"\n"))))
        check("basename POSIX", o("basename","/tmp/flatcore-test/").strip() == b"flatcore-test")
        check("dirname POSIX", o("dirname","/tmp/flatcore-test/file.txt").strip() == b"/tmp/flatcore-test")
        check("basename Windows", o("basename",r"C:\folder\file.txt").strip() == b"file.txt")
        check("basename root", o("basename","/").strip() == b"/")
        check("basename drive root", o("basename","C:\\").strip() == b"\\")
        check("dirname relative", o("dirname","file.txt").strip() == b".")
        check("dirname root", o("dirname","/file.txt").strip() == b"/")
        check("dirname Windows", o("dirname",r"C:\folder\file.txt").strip() == r"C:\folder".encode())
        check("dirname drive root", o("dirname",r"C:\file.txt").strip() == b"C:\\")
        c("pwd"); c("pwd","unexpected",ok=False)
        check("hostname", bool(o("hostname").strip()))
        if has_command("id"):
            check("id", o("id").startswith(b"uid=") and b" gid=" in o("id"))
        if has_command("sync"):
            c("sync")
        if has_command("sleep"):
            c("sleep","0")

        # cat: stdin, dash, empty, binary operands, missing input continuation
        p1=b"first\0chunk\n"; p2=b"second\r\n"
        put(w,"cat1",p1); put(w,"cat2",p2); put(w,"empty",b"")
        for args, data, expected in [(("cat","cat1","cat2"),None,p1+p2),(("cat","-"),p2,p2),(("cat",),p1,p1),(("cat","empty"),None,b"")]:
            r=subprocess.run([str(BINARY),*args],cwd=w,input=data,stdout=subprocess.PIPE,stderr=subprocess.PIPE)
            if r.returncode != 0 or r.stdout != expected:
                fail(f"cat {args}: expected exit 0 and stdout {expected!r}", r)
        r=subprocess.run([str(BINARY),"cat","missing","cat1"],cwd=w,stdout=subprocess.PIPE,stderr=subprocess.PIPE)
        check("cat continues after missing operand",r.returncode!=0 and r.stdout==p1)

        put(w,"input.txt","assembly userspace\n")
        check("cp help",o("cp","--help").startswith(b"Usage: cp "))
        check("mv version",o("mv","--version").strip()==b"Flatcore mv 0.1")
        c("cp","input.txt","copy"); check("cp bytes",(w/"copy").read_bytes()==(w/"input.txt").read_bytes())
        c("mkdir","cpdir"); put(w,"dest","preserved\n"); c("cp","cpdir","dest",ok=False)
        check("cp dir preserves destination",(w/"dest").read_text().strip()=="preserved")
        c("rm","dest"); c("rmdir","cpdir"); c("cp","--","input.txt","input.txt",ok=False)
        put(w,"hard-source","hard-link source data\n")
        try:
            os.link(w/"hard-source",w/"hard-alias"); c("cp","hard-source","hard-alias",ok=False)
            check("cp hardlink unchanged",(w/"hard-source").read_text().strip()=="hard-link source data")
        except OSError: pass
        c("mv","copy","moved"); absent("copy")
        c("mkdir","move target"); put(w,"move source","move into dir\n"); c("mv","move source","move target")
        check("mv into directory",(w/"move target/move source").exists())
        c("mkdir","move source dir"); put(w,"move source dir/inside","directory move\n")
        c("mv","move source dir/","move target/")
        check("mv directory into directory",(w/"move target/move source dir/inside").exists())
        put(w,"old","old\n"); put(w,"new","new\n"); c("mv","--","new","old")
        check("mv replaces destination",(w/"old").read_text().strip()=="new"); absent("new")

        # ls option matrix, dot entries, multiple operands, -- operands
        c("mkdir","lsdir"); put(w,"lsdir/visible"); put(w,"lsdir/.hidden"); put(w,"file1"); put(w,"file2"); put(w,"-leading")
        listing=o("ls","lsdir"); check("ls hides dotfiles",b"visible" in listing and b".hidden" not in listing)
        long=o("ls","-la","lsdir"); check("ls long/all",b".hidden" in long and b"visible" in long)
        almost=o("ls","-A","lsdir"); check("ls almost all",b".hidden" in almost and b"\n.\n" not in almost and b"\n..\n" not in almost)
        allout=o("ls","-a","lsdir"); check("ls all",b"." in allout and b".." in allout)
        check("ls -d",o("ls","-d","lsdir").strip()==b"lsdir")
        multi=o("ls","file1","file2"); check("ls multiple operands",b"file1" in multi and b"file2" in multi)
        check("ls -- leading",b"-leading" in o("ls","--","./-leading"))
        check("ls version",b"Flatcore ls" in o("ls","--version"))
        check("ls help",b"--almost-all" in o("ls","--help"))
        c("ls","--not-a-real-option",ok=False)

        # mkdir: -p, symlink parent, verbose, modes, invalid arguments
        c("mkdir","-p","tree/a/b"); c("mkdir","-p","tree/a/b")
        check("mkdir parents",(w/"tree/a/b").is_dir())
        c("mkdir","symlink-target")
        try:
            os.symlink("symlink-target",w/"symlink-parent",target_is_directory=True)
            c("mkdir","-p","symlink-parent/child")
            check("mkdir follows symlink parent",(w/"symlink-target/child").is_dir())
        except OSError: pass
        check("mkdir verbose",b"created directory" in o("mkdir","-pv","verbose/a/b"))
        c("mkdir","-m","700","mode700"); c("mkdir","--mode=755","mode755")
        if not WINDOWS:
            check("mkdir mode 700",oct((w/"mode700").stat().st_mode&0o777)[2:]=="700")
            check("mkdir mode 755",oct((w/"mode755").stat().st_mode&0o777)[2:]=="755")
        c("mkdir","--","-mkdir-leading"); c("mkdir","mode700",ok=False); c("mkdir","-m","888","badmode",ok=False)
        put(w,"blocker","not a dir"); c("mkdir","-p","blocker/child",ok=False)
        check("mkdir help",b"--parents" in o("mkdir","--help")); check("mkdir version",b"Flatcore mkdir" in o("mkdir","--version"))

        # rm/rmdir safety, links, recursive traversal, depth guard, verbosity
        check("rm help",b"--force" in o("rm","--help") and b"--recursive" in o("rm","--help"))
        check("rm version",b"Flatcore rm" in o("rm","--version")); c("rm","-f","missing")
        try:
            os.symlink("no-target",w/"dangling"); c("rm","dangling"); absent("dangling")
            put(w,"link-target"); os.symlink("link-target",w/"file-link"); c("rm","file-link")
            check("rm unlinks not target",(w/"link-target").exists())
        except OSError: pass
        put(w,"verbose-file"); check("rm verbose",b"removed" in o("rm","-v","verbose-file"))
        c("mkdir","empty-rm"); check("rm -d verbose",b"removed" in o("rm","-dv","empty-rm"))
        c("mkdir","empty-rec"); check("rm -rv",b"removed" in o("rm","-rv","empty-rec"))
        c("mkdir","nonempty"); put(w,"nonempty/file"); c("rm","-d","nonempty",ok=False)
        check("rm -d keeps content",(w/"nonempty/file").exists()); c("rm","nonempty/file"); c("rm","-d","nonempty")
        c("mkdir","-p","recursive/a/b"); put(w,"recursive/a/b/deep"); put(w,"recursive/.hidden")
        c("mkdir","outside"); put(w,"outside/keep")
        try: os.symlink("../outside",w/"recursive/link",target_is_directory=True)
        except OSError: pass
        c("rm","-r","recursive"); absent("recursive"); check("rm doesn't follow symlink",(w/"outside/keep").exists())
        c("rm","-R","outside"); absent("outside")
        c("mkdir","-p","deep/a/b/c/d/e/f/g/h/i"); put(w,"deep/a/b/c/d/e/f/g/h/i/file")
        c("rm","-r","deep",ok=False); check("rm iterator limit",(w/"deep/a/b/c/d/e/f/g/h/i/file").exists())
        c("rm","deep/a/b/c/d/e/f/g/h/i/file")
        for d in ["deep/a/b/c/d/e/f/g/h/i","deep/a/b/c/d/e/f/g/h","deep/a/b/c/d/e/f/g","deep/a/b/c/d/e/f","deep/a/b/c/d/e","deep/a/b/c/d","deep/a/b/c","deep/a/b","deep/a","deep"]:
            c("rmdir",d)
        put(w,"-rm-leading"); c("rm","--","./-rm-leading")
        c("rm","lsdir/visible","lsdir/.hidden","file1","file2","./-leading"); c("rmdir","lsdir")
        c("rmdir","-p","tree/a/b"); absent("tree")
        c("mkdir","-p","chain/a/b"); c("rmdir","-p","chain/a/b"); absent("chain")
        c("mkdir","-p","dotchain/a/b"); c("rmdir","-p","./dotchain/a/b"); absent("dotchain")
        c("mkdir","-p","rv/a/b"); rv=o("rmdir","-pv","rv/a/b")
        check("rmdir verbose parents",all(x in rv for x in (b"rv/a/b",b"rv/a",b"rv")))
        check("rmdir help",b"--parents" in o("rmdir","--help")); check("rmdir version",b"Flatcore rmdir" in o("rmdir","--version"))
        c("rmdir","--not-a-real-option",ok=False)
        c("mkdir","rdnonempty"); put(w,"rdnonempty/file"); c("rmdir","rdnonempty",ok=False)
        check("rmdir preserves nonempty",(w/"rdnonempty/file").exists()); c("rm","rdnonempty/file"); c("rmdir","rdnonempty")
        for d in ["mode700","mode755","-mkdir-leading"]:
            c("rmdir",d if not d.startswith("-") else "./"+d)

        # ln/readlink/stat, hidden and readonly metadata
        if has_command("ln") and has_command("readlink"):
            c("ln","-s","input.txt","input-link"); check("readlink",o("readlink","input-link").strip()==b"input.txt")
            check("stat symlink",b"symbolic link" in o("stat","input-link"))
            c("ln","input.txt","hard-link"); check("hard link",(w/"hard-link").read_bytes()==(w/"input.txt").read_bytes())
        put(w,"stat-file","stat-data\n"); so=o("stat","stat-file")
        check("stat file fields",b"Size: 10 bytes" in so and b"regular file" in so and b"Hidden: no" in so and b"Read-only: no" in so)
        put(w,".hidden-stat"); check("stat dotfile",b"Hidden: yes" in o("stat",".hidden-stat"))
        c("mkdir","statdir"); put(w,"statdir/.nested"); put(w,"statdir/visible")
        check("stat nested hidden",b"Hidden: yes" in o("stat","statdir/.nested"))
        sv=o("stat","statdir/visible"); check("stat visible in dir",b"Hidden: no" in sv and b"Native hidden: no" in sv)
        c("mkdir",".hidden-dir"); check("stat trailing slash",b"Hidden: yes" in o("stat",".hidden-dir/"))
        if not WINDOWS:
            os.chmod(w/"stat-file",0o444); check("stat readonly",b"Read-only: yes" in o("stat","stat-file")); os.chmod(w/"stat-file",0o644)
        c("stat","missing-stat",ok=False); c("stat",ok=False)
        c("mkdir","stat-directory"); check("stat directory",b"Type: directory" in o("stat","stat-directory")); c("rmdir","stat-directory")

        # touch: creation, flags, reference timestamps, symlinks, failures
        c("touch","touch-created"); c("touch","touch-one","touch-two")
        check("touch multiple",(w/"touch-created").exists() and (w/"touch-one").exists() and (w/"touch-two").exists())
        c("touch","-a","touch-created"); c("touch","-m","touch-created"); c("touch","-am","touch-created")
        put(w,"reference"); put(w,"reference-target"); c("touch","-r","reference","reference-target")
        check("touch reference timestamps",int((w/"reference").stat().st_mtime)==int((w/"reference-target").stat().st_mtime))
        c("touch","-a","-r","reference","reference-target"); c("touch","-m","-r","reference","reference-target"); c("touch","-am","-r","reference","reference-target")
        try:
            put(w,"sym-target"); os.symlink("sym-target",w/"sym")
            c("touch","-a","-r","reference","sym"); c("touch","-m","-r","reference","sym")
            os.symlink("dangling-target",w/"dangling-touch"); c("touch","dangling-touch")
            check("touch dangling symlink target",(w/"dangling-target").exists())
        except OSError: pass
        c("touch","-r","missing-reference","reference-target",ok=False)
        c("touch","-c","not-created"); c("touch","--no-create","not-created-long")
        check("touch no-create",not (w/"not-created").exists() and not (w/"not-created-long").exists())
        put(w,"-touch-leading"); c("touch","--","./-touch-leading")
        check("touch help",b"--no-create" in o("touch","--help")); check("touch version",b"Flatcore touch 0.1" in o("touch","--version"))
        c("touch","--not-a-real-option",ok=False); c("mkdir","touch-parent")
        c("touch","touch-parent/missing/child","touch-after-error",ok=False)
        check("touch continues after error",(w/"touch-after-error").exists()); c("rm","touch-after-error"); c("rmdir","touch-parent"); c("touch",ok=False)
        if has_command("chmod"):
            c("touch","mode"); c("chmod","600","mode")
            check("chmod",oct((w/"mode").stat().st_mode&0o777)[2:]=="600")

        # utility coverage
        if has_command("wc"):
            put(w,"wc.txt","a b\nc\n"); check("wc",o("wc","wc.txt").strip()==b"2 3 6")
        put(w,"lines","".join(f"line{i}\n" for i in range(1,13)))
        check("head",o("head","lines")== "".join(f"line{i}\n" for i in range(1,11)).encode())
        check("symlink dispatch",o("echo","symlink-dispatch").strip()==b"symlink-dispatch")
        c("rm","missing-file",ok=False); c("cat","missing-file",ok=False)

        if WINDOWS:
            # Native Windows file attributes, path spaces, and directory junctions.
            spaced=w/"path with spaces"; c("mkdir",str(spaced)); c("mkdir","-p",str(spaced/"nested/one/two"))
            check("Windows path spaces",(spaced/"nested/one/two").is_dir())
            put(w,"readonly.txt"); k=ctypes.windll.kernel32
            k.SetFileAttributesW(str(w/"readonly.txt"),0x1)
            check("Windows readonly attribute",b"Read-only: yes" in o("stat","readonly.txt"))
            k.SetFileAttributesW(str(w/"readonly.txt"),0x80)
            put(w,"native-hidden.txt"); k.SetFileAttributesW(str(w/"native-hidden.txt"),0x2)
            nh=o("stat","native-hidden.txt"); check("Windows native hidden",b"Hidden: no" in nh and b"Native hidden: yes" in nh)
            k.SetFileAttributesW(str(w/"native-hidden.txt"),0x80)
            c("mkdir","junction-target")
            try:
                os.symlink(str(w/"junction-target"),w/"junction-parent",target_is_directory=True)
                c("mkdir","-p","junction-parent/child")
                check("Windows junction parent",(w/"junction-target/child").is_dir())
            except OSError: pass

    print(f"Flatcore unified Python tests passed ({CHECKS} checks).")

def main():
    if not BINARY.is_file():
        fail(f"Flatcore executable not found: {BINARY}")
    platform_tests()
    command_tests()
    return 0

if __name__ == "__main__":
    raise SystemExit(main())
