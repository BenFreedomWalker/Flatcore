#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
BUILD_DIR="${1:-$ROOT_DIR/build}"
case "$BUILD_DIR" in
    /*) ;;
    *) BUILD_DIR="$ROOT_DIR/$BUILD_DIR" ;;
esac
BIN="$BUILD_DIR/flatcore"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

[[ -x "$BIN" ]] || { printf 'error: missing executable: %s\n' "$BIN" >&2; exit 1; }
"$BIN" true
if "$BIN" false; then
    printf 'false returned success unexpectedly\n' >&2
    exit 1
fi

expected='Flatcore smoke test'
actual="$("$BIN" echo "$expected")"
[[ "$actual" == "$expected" ]]
[[ "$("$BIN" echo -n "$expected")" == "$expected" ]]
[[ "$("$BIN" uptime --help | head -n 1)" == 'Usage: uptime [options]' ]]
[[ "$("$BIN" uptime --version)" == 'Flatcore uptime 0.1' ]]
[[ "$("$BIN" uptime -p)" == up* ]]
[[ "$("$BIN" uptime --since)" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}\ [0-9]{2}:[0-9]{2}:[0-9]{2}\ UTC$ ]]
[[ "$("$BIN" uptime)" =~ ^\ [0-9]{2}:[0-9]{2}:[0-9]{2}\ up\ [0-9]+:[0-9]{2}$ ]]
[[ "$("$BIN" basename '/tmp/flatcore-test/')" == 'flatcore-test' ]]
[[ "$("$BIN" dirname '/tmp/flatcore-test/file.txt')" == '/tmp/flatcore-test' ]]
[[ "$("$BIN" pwd)" == "$(pwd -P)" ]]
[[ "$("$BIN" basename 'C:\folder\file.txt')" == 'file.txt' ]]
[[ "$("$BIN" basename '/')" == '/' ]]
[[ "$("$BIN" basename 'C:\')" == '\' ]]
[[ "$("$BIN" dirname 'file.txt')" == '.' ]]
[[ "$("$BIN" dirname '/file.txt')" == '/' ]]
[[ "$("$BIN" dirname 'C:\folder\file.txt')" == 'C:\folder' ]]
[[ "$("$BIN" dirname 'C:\file.txt')" == 'C:\' ]]
if "$BIN" pwd unexpected >/dev/null 2>&1; then
    printf 'pwd accepted an unexpected operand\n' >&2
    exit 1
fi

(
    cd "$TMP_DIR"
    [[ "$("$BIN" pwd)" == "$TMP_DIR" ]]
    "$BIN" touch sample.txt
    "$BIN" echo 'assembly userspace' > input.txt
    printf 'first\000chunk\n' > cat-first.bin
    printf 'second\r\n' > cat-second.bin
    : > cat-empty.bin
    cat cat-first.bin cat-second.bin > cat-expected.bin
    "$BIN" cat cat-first.bin cat-second.bin > cat-actual.bin
    cmp cat-expected.bin cat-actual.bin
    "$BIN" cat cat-empty.bin > cat-empty-output.bin
    cmp cat-empty.bin cat-empty-output.bin
    "$BIN" cat < cat-first.bin > cat-stdin-output.bin
    cmp cat-first.bin cat-stdin-output.bin
    "$BIN" cat - < cat-second.bin > cat-dash-output.bin
    cmp cat-second.bin cat-dash-output.bin
    if "$BIN" cat missing-cat-file cat-first.bin > cat-after-error.bin 2>/dev/null; then
        printf 'cat succeeded despite a missing input file\n' >&2
        exit 1
    fi
    cmp cat-first.bin cat-after-error.bin
    "$BIN" cp --help > cp-help.txt
    grep -q '^Usage: cp ' cp-help.txt
    "$BIN" mv --version > mv-version.txt
    grep -qx 'Flatcore mv 0.1' mv-version.txt
    "$BIN" cp input.txt copied.txt
    cmp input.txt copied.txt
    "$BIN" mkdir cp-source-dir
    printf '%s\n' 'destination preserved' > cp-directory-destination.txt
    if "$BIN" cp cp-source-dir cp-directory-destination.txt >/dev/null 2>&1; then
        printf '%s\n' 'cp accepted a directory source' >&2
        exit 1
    fi
    grep -qx 'destination preserved' cp-directory-destination.txt
    "$BIN" rm cp-directory-destination.txt
    "$BIN" rmdir cp-source-dir
    if "$BIN" cp -- input.txt input.txt >/dev/null 2>&1; then
        printf 'cp accepted identical source and destination paths\n' >&2
        exit 1
    fi
    printf 'hard-link source data\n' > cp-hardlink-original.txt
    "$BIN" ln cp-hardlink-original.txt cp-hardlink-alias.txt
    if "$BIN" cp cp-hardlink-original.txt cp-hardlink-alias.txt >/dev/null 2>&1; then
        printf 'cp accepted hard-link aliases\n' >&2
        exit 1
    fi
    cmp cp-hardlink-original.txt cp-hardlink-alias.txt
    grep -qx 'hard-link source data' cp-hardlink-original.txt
    cmp input.txt copied.txt
    "$BIN" mv copied.txt moved.txt
    cmp input.txt moved.txt
    "$BIN" mkdir 'mv target dir'
    printf 'move into directory\n' > 'mv source file.txt'
    "$BIN" mv 'mv source file.txt' 'mv target dir'
    grep -qx 'move into directory' 'mv target dir/mv source file.txt'
    test ! -e 'mv source file.txt'
    "$BIN" mkdir 'mv source dir'
    printf 'move directory into directory\n' > 'mv source dir/inside.txt'
    "$BIN" mv 'mv source dir/' 'mv target dir/'
    grep -qx 'move directory into directory' 'mv target dir/mv source dir/inside.txt'
    test ! -e 'mv source dir'
    printf 'old destination\n' > move-destination.txt
    printf 'new source\n' > move-source.txt
    "$BIN" mv -- move-source.txt move-destination.txt
    grep -qx 'new source' move-destination.txt
    test ! -e move-source.txt

    "$BIN" mkdir ls-dir
    printf 'visible\n' > ls-dir/visible
    printf 'secret\n' > ls-dir/.hidden
    printf 'first\n' > ls-file-one
    printf 'second\n' > ls-file-two
    printf 'leading\n' > ./-ls-leading
    "$BIN" ls ls-dir > ls-default.txt
    grep -qx 'visible' ls-default.txt
    if grep -q '\.hidden' ls-default.txt; then
        printf 'ls showed a hidden file by default\n' >&2
        exit 1
    fi
    "$BIN" ls -la ls-dir > ls-long.txt
    grep -Eq '^d[rwx-]{9} ' ls-long.txt
    grep -q '\.hidden$' ls-long.txt
    grep -q 'visible$' ls-long.txt
    "$BIN" ls -A ls-dir > ls-almost.txt
    grep -qx '\.hidden' ls-almost.txt
    if grep -qx '\.' ls-almost.txt || grep -qx '\.\.' ls-almost.txt; then
        printf 'ls -A included dot entries\n' >&2
        exit 1
    fi
    "$BIN" ls -a ls-dir > ls-all.txt
    grep -qx '\.' ls-all.txt
    grep -qx '\.\.' ls-all.txt
    [[ "$("$BIN" ls -d ls-dir)" == 'ls-dir' ]]
    "$BIN" ls ls-file-one ls-file-two > ls-multiple.txt
    grep -qx 'ls-file-one' ls-multiple.txt
    grep -qx 'ls-file-two' ls-multiple.txt
    "$BIN" ls -- ./-ls-leading > ls-leading.txt
    grep -qx './-ls-leading' ls-leading.txt
    "$BIN" ls --version > ls-version.txt
    grep -q 'Flatcore ls' ls-version.txt
    "$BIN" ls --help > ls-help.txt
    grep -q -- '--almost-all' ls-help.txt
    if "$BIN" ls --not-a-real-option >/dev/null 2>&1; then
        printf 'ls accepted an unknown option\n' >&2
        exit 1
    fi

    # mkdir: recursive creation, existing parents, modes, verbose output.
    "$BIN" mkdir -p mkdir-tree/one/two
    [[ -d mkdir-tree/one/two ]]
    "$BIN" mkdir mkdir-symlink-target
    ln -s mkdir-symlink-target mkdir-symlink-parent
    "$BIN" mkdir -p mkdir-symlink-parent/child
    [[ -d mkdir-symlink-target/child ]]
    "$BIN" mkdir -p mkdir-tree/one/two
    "$BIN" mkdir -pv mkdir-verbose/a/b > mkdir-verbose.txt
    [[ -d mkdir-verbose/a/b ]]
    grep -q "created directory 'mkdir-verbose" mkdir-verbose.txt
    "$BIN" mkdir -m 700 mkdir-mode
    [[ "$(stat -c '%a' mkdir-mode)" == '700' ]]
    "$BIN" mkdir --mode=755 mkdir-mode-long
    [[ "$(stat -c '%a' mkdir-mode-long)" == '755' ]]
    "$BIN" mkdir -- -mkdir-leading
    [[ -d ./-mkdir-leading ]]
    if "$BIN" mkdir mkdir-mode; then
        printf 'mkdir succeeded for an existing directory without -p\n' >&2
        exit 1
    fi
    if "$BIN" mkdir -m 888 mkdir-invalid-mode; then
        printf 'mkdir accepted an invalid octal mode\n' >&2
        exit 1
    fi
    printf 'not a directory\n' > mkdir-blocker
    if "$BIN" mkdir -p mkdir-blocker/child; then
        printf 'mkdir -p accepted a non-directory parent\n' >&2
        exit 1
    fi
    "$BIN" mkdir --version > mkdir-version.txt
    grep -q 'Flatcore mkdir' mkdir-version.txt
    "$BIN" mkdir --help > mkdir-help.txt
    grep -q -- '--parents' mkdir-help.txt

    "$BIN" rm mkdir-blocker
    "$BIN" rm --help > rm-help.txt
    grep -q -- '--force' rm-help.txt
    grep -q -- '--recursive' rm-help.txt
    "$BIN" rm --version > rm-version.txt
    grep -q 'Flatcore rm' rm-version.txt
    "$BIN" rm -f missing-rm-file
    ln -s missing-rm-target rm-dangling-link
    "$BIN" rm rm-dangling-link
    [[ ! -L rm-dangling-link ]]
    ln -s missing-rm-target rm-force-dangling-link
    "$BIN" rm -f rm-force-dangling-link
    [[ ! -L rm-force-dangling-link ]]
    printf 'keep target\n' > rm-link-target
    ln -s rm-link-target rm-file-link
    "$BIN" rm rm-file-link
    [[ -f rm-link-target && ! -L rm-file-link ]]
    printf 'verbose removal\n' > rm-verbose-file
    "$BIN" rm -v rm-verbose-file > rm-verbose.txt
    grep -q "removed 'rm-verbose-file'" rm-verbose.txt
    "$BIN" mkdir rm-empty-dir
    "$BIN" rm -dv rm-empty-dir > rm-dir-verbose.txt
    grep -q "removed 'rm-empty-dir'" rm-dir-verbose.txt
    "$BIN" mkdir rm-recursive-empty-dir
    "$BIN" rm -rv rm-recursive-empty-dir > rm-recursive-empty-verbose.txt
    grep -q "removed 'rm-recursive-empty-dir'" rm-recursive-empty-verbose.txt
    "$BIN" mkdir rm-nonempty-dir
    printf 'keep\n' > rm-nonempty-dir/file
    if "$BIN" rm -d rm-nonempty-dir; then
        printf 'rm -d removed a non-empty directory\n' >&2
        exit 1
    fi
    "$BIN" rm rm-nonempty-dir/file
    "$BIN" rm -d rm-nonempty-dir

    # Recursive removal covers nested and hidden entries, and never follows links.
    "$BIN" mkdir -p rm-recursive-tree/one/two
    printf 'deep\n' > rm-recursive-tree/one/two/deep.txt
    printf 'hidden\n' > rm-recursive-tree/.hidden
    "$BIN" mkdir rm-recursive-outside
    printf 'outside\n' > rm-recursive-outside/keep.txt
    if ln -s ../rm-recursive-outside rm-recursive-tree/link-to-outside 2>/dev/null; then
        "$BIN" rm -r rm-recursive-tree
        [[ ! -e rm-recursive-tree && -f rm-recursive-outside/keep.txt ]]
    else
        "$BIN" rm -r rm-recursive-tree
        [[ ! -e rm-recursive-tree ]]
    fi
    "$BIN" rm -R rm-recursive-outside
    [[ ! -e rm-recursive-outside ]]

    "$BIN" mkdir -p rm-recursive-long/a/b/c/d/e/f/g/h/i
    printf 'deep\n' > rm-recursive-long/a/b/c/d/e/f/g/h/i/file
    if "$BIN" rm -r rm-recursive-long 2>/dev/null; then
        printf 'rm -r unexpectedly traversed beyond the iterator limit\n' >&2
        exit 1
    fi
    [[ -f rm-recursive-long/a/b/c/d/e/f/g/h/i/file ]]
    "$BIN" rm rm-recursive-long/a/b/c/d/e/f/g/h/i/file
    "$BIN" rmdir rm-recursive-long/a/b/c/d/e/f/g/h/i
    "$BIN" rmdir rm-recursive-long/a/b/c/d/e/f/g/h
    "$BIN" rmdir rm-recursive-long/a/b/c/d/e/f/g
    "$BIN" rmdir rm-recursive-long/a/b/c/d/e/f
    "$BIN" rmdir rm-recursive-long/a/b/c/d/e
    "$BIN" rmdir rm-recursive-long/a/b/c/d
    "$BIN" rmdir rm-recursive-long/a/b/c
    "$BIN" rmdir rm-recursive-long/a/b
    "$BIN" rmdir rm-recursive-long/a
    "$BIN" rmdir rm-recursive-long

    printf 'leading\n' > ./-rm-leading
    "$BIN" rm -- ./-rm-leading
    "$BIN" rm ls-dir/visible ls-dir/.hidden ls-file-one ls-file-two ./-ls-leading
    "$BIN" rmdir ls-dir
    "$BIN" rmdir -p mkdir-tree/one/two
    [[ ! -e mkdir-tree ]]

    "$BIN" mkdir -p rmdir-chain/one/two
    "$BIN" rmdir -p rmdir-chain/one/two
    [[ ! -e rmdir-chain ]]
    "$BIN" mkdir -p rmdir-dot/a/b
    "$BIN" rmdir -p ./rmdir-dot/a/b
    [[ ! -e rmdir-dot ]]
    "$BIN" mkdir -p rmdir-verbose/a/b
    "$BIN" rmdir -pv rmdir-verbose/a/b > rmdir-verbose.txt
    grep -q "removed 'rmdir-verbose/a/b'" rmdir-verbose.txt
    grep -q "removed 'rmdir-verbose/a'" rmdir-verbose.txt
    grep -q "removed 'rmdir-verbose'" rmdir-verbose.txt
    "$BIN" rmdir --help > rmdir-help.txt
    grep -q -- '--parents' rmdir-help.txt
    "$BIN" rmdir --version > rmdir-version.txt
    grep -q 'Flatcore rmdir' rmdir-version.txt
    if "$BIN" rmdir --not-a-real-option >/dev/null 2>&1; then
        printf 'rmdir accepted an unknown option\n' >&2
        exit 1
    fi
    "$BIN" mkdir rmdir-nonempty
    printf 'keep\n' > rmdir-nonempty/file
    if "$BIN" rmdir rmdir-nonempty; then
        printf 'rmdir removed a non-empty directory\n' >&2
        exit 1
    fi
    [[ -d rmdir-nonempty ]]
    "$BIN" rm rmdir-nonempty/file
    "$BIN" rmdir rmdir-nonempty
    "$BIN" rmdir mkdir-verbose/a/b
    "$BIN" rmdir mkdir-verbose/a
    "$BIN" rmdir mkdir-verbose
    "$BIN" rmdir mkdir-mode
    "$BIN" rmdir mkdir-mode-long
    "$BIN" rmdir ./-mkdir-leading
    "$BIN" mkdir sample-dir
    "$BIN" stat sample-dir > stat-directory-output.txt
    grep -q '^  Type: directory$' stat-directory-output.txt
    "$BIN" rmdir sample-dir

    "$BIN" ln -s input.txt input-link
    [[ "$("$BIN" readlink input-link)" == 'input.txt' ]]
    "$BIN" stat input-link > stat-link-output.txt
    grep -q '^  Type: symbolic link$' stat-link-output.txt
    "$BIN" ln input.txt hard-link
    cmp input.txt hard-link

    printf 'stat-data\n' > stat-file.txt
    "$BIN" stat stat-file.txt > stat-output.txt
    grep -q '^  Size: 10 bytes$' stat-output.txt
    grep -q '^  Type: regular file$' stat-output.txt
    grep -q '^  Hidden: no$' stat-output.txt
    grep -q '^  Read-only: no$' stat-output.txt
    printf 'hidden\n' > .stat-hidden
    "$BIN" stat .stat-hidden > stat-hidden-output.txt
    grep -q '^  Hidden: yes$' stat-hidden-output.txt

    # Hidden status follows the basename, not an earlier path component.
    "$BIN" mkdir stat-hidden-dir
    printf 'nested hidden\n' > stat-hidden-dir/.nested-hidden
    printf 'nested visible\n' > stat-hidden-dir/visible
    "$BIN" stat stat-hidden-dir/.nested-hidden > stat-nested-hidden-output.txt
    grep -q '^  Hidden: yes$' stat-nested-hidden-output.txt
    "$BIN" stat stat-hidden-dir/visible > stat-nested-visible-output.txt
    grep -q '^  Hidden: no$' stat-nested-visible-output.txt
    grep -q '^  Native hidden: no$' stat-nested-visible-output.txt
    "$BIN" mkdir .stat-hidden-dir
    "$BIN" stat .stat-hidden-dir/ > stat-hidden-directory-output.txt
    grep -q '^  Hidden: yes$' stat-hidden-directory-output.txt

    # Read-only follows the native permission representation.
    chmod 444 stat-file.txt
    "$BIN" stat stat-file.txt > stat-readonly-output.txt
    grep -q '^  Read-only: yes$' stat-readonly-output.txt
    chmod 644 stat-file.txt

    if "$BIN" stat missing-stat-file >/dev/null 2>&1; then
        printf 'stat succeeded for a missing path\n' >&2
        exit 1
    fi
    if "$BIN" stat >/dev/null 2>&1; then
        printf 'stat accepted a missing operand\n' >&2
        exit 1
    fi

    # touch: create, multiple operands, clustered flags, no-create, and options.
    "$BIN" touch touch-created.txt
    [[ -f touch-created.txt ]]
    "$BIN" touch touch-one.txt touch-two.txt
    [[ -f touch-one.txt && -f touch-two.txt ]]
    "$BIN" touch -a touch-created.txt
    "$BIN" touch -m touch-created.txt
    "$BIN" touch -am touch-created.txt
    printf 'reference\n' > touch-reference.txt
    printf 'target\n' > touch-reference-target.txt
    "$BIN" touch -r touch-reference.txt touch-reference-target.txt
    [[ "$(stat -c '%X %Y' touch-reference.txt)" == "$(stat -c '%X %Y' touch-reference-target.txt)" ]]

    # Selected reference timestamps must leave the unselected field untouched.
    touch -a -t 200101010101.01 touch-reference.txt
    touch -m -t 200202020202.02 touch-reference.txt
    touch -a -t 200303030303.03 touch-reference-target.txt
    touch -m -t 200404040404.04 touch-reference-target.txt
    target_mtime="$(stat -c '%Y' touch-reference-target.txt)"
    "$BIN" touch -a -r touch-reference.txt touch-reference-target.txt
    [[ "$(stat -c '%X' touch-reference-target.txt)" == "$(stat -c '%X' touch-reference.txt)" ]]
    [[ "$(stat -c '%Y' touch-reference-target.txt)" == "$target_mtime" ]]

    target_atime="$(stat -c '%X' touch-reference-target.txt)"
    "$BIN" touch -m -r touch-reference.txt touch-reference-target.txt
    [[ "$(stat -c '%Y' touch-reference-target.txt)" == "$(stat -c '%Y' touch-reference.txt)" ]]
    [[ "$(stat -c '%X' touch-reference-target.txt)" == "$target_atime" ]]

    "$BIN" touch -am -r touch-reference.txt touch-reference-target.txt
    [[ "$(stat -c '%X %Y' touch-reference.txt)" == "$(stat -c '%X %Y' touch-reference-target.txt)" ]]

    # Timestamp selection through a symlink must preserve the target's
    # unselected timestamp, not copy metadata from the link itself.
    printf 'symlink target\n' > touch-symlink-target.txt
    ln -s touch-symlink-target.txt touch-symlink.txt
    touch -a -t 200101010101.01 touch-symlink-target.txt
    touch -m -t 200202020202.02 touch-symlink-target.txt
    target_mtime="$(stat -c '%Y' touch-symlink-target.txt)"
    "$BIN" touch -a -r touch-reference.txt touch-symlink.txt
    [[ "$(stat -c '%Y' touch-symlink-target.txt)" == "$target_mtime" ]]
    target_atime="$(stat -c '%X' touch-symlink-target.txt)"
    "$BIN" touch -m -r touch-reference.txt touch-symlink.txt
    [[ "$(stat -c '%X' touch-symlink-target.txt)" == "$target_atime" ]]

    # A dangling symbolic link is retained and its missing target is created.
    ln -s touch-dangling-target.txt touch-dangling-link.txt
    "$BIN" touch touch-dangling-link.txt
    [[ -L touch-dangling-link.txt && -f touch-dangling-target.txt ]]

    # -c suppresses creation, not updates to existing files.
    touch -m -t 200101010101.01 touch-reference-target.txt
    target_mtime="$(stat -c '%Y' touch-reference-target.txt)"
    "$BIN" touch -c touch-reference-target.txt
    [[ "$(stat -c '%Y' touch-reference-target.txt)" -gt "$target_mtime" ]]

    # A missing reference must fail before changing any destination.
    target_mtime="$(stat -c '%Y' touch-reference-target.txt)"
    if "$BIN" touch -r missing-touch-reference.txt touch-reference-target.txt >/dev/null 2>&1; then
        printf "touch accepted a missing reference file\n" >&2
        exit 1
    fi
    [[ "$(stat -c '%Y' touch-reference-target.txt)" == "$target_mtime" ]]
    "$BIN" touch -c missing-touch-file
    [[ ! -e missing-touch-file ]]
    "$BIN" touch --no-create missing-touch-file-long
    [[ ! -e missing-touch-file-long ]]
    printf "leading\n" > ./-touch-leading
    "$BIN" touch -- ./-touch-leading
    "$BIN" touch --help > touch-help.txt
    grep -q -- "--no-create" touch-help.txt
    "$BIN" touch --version > touch-version.txt
    grep -q "Flatcore touch" touch-version.txt
    if "$BIN" touch --not-a-real-option >/dev/null 2>&1; then
        printf "touch accepted an unknown option\n" >&2
        exit 1
    fi
    "$BIN" mkdir touch-error-parent
    if "$BIN" touch touch-error-parent/missing/child.txt touch-after-error.txt >/dev/null 2>&1; then
        printf "touch succeeded despite an operand error\n" >&2
        exit 1
    fi
    [[ -f touch-after-error.txt ]]
    "$BIN" rm touch-after-error.txt
    "$BIN" rmdir touch-error-parent
    if "$BIN" touch >/dev/null 2>&1; then
        printf "touch accepted a missing operand\n" >&2
        exit 1
    fi

    "$BIN" touch mode.txt
    "$BIN" chmod 600 mode.txt
    [[ "$(stat -c '%a' mode.txt)" == '600' ]]
    "$BIN" sync
    id_output="$("$BIN" id)"
    [[ "$id_output" == uid=* ]]
    [[ "$id_output" == *' gid='* ]]
    [[ -n "$("$BIN" hostname)" ]]
    [[ "$("$BIN" uptime)" =~ ^\ [0-9]{2}:[0-9]{2}:[0-9]{2}\ up\ [0-9]+:[0-9]{2}$ ]]
    "$BIN" sleep 0

    printf 'a b\nc\n' > wc.txt
    [[ "$("$BIN" wc wc.txt)" == '2 3 6' ]]

    for n in {1..12}; do printf 'line%s\n' "$n"; done > all-lines.txt
    for n in {1..10}; do printf 'line%s\n' "$n"; done > expected-head.txt
    "$BIN" head all-lines.txt > actual-head.txt
    cmp expected-head.txt actual-head.txt

    [[ "$("$BIN" echo symlink-dispatch)" == 'symlink-dispatch' ]]

    "$BIN" rm cp-hardlink-original.txt cp-hardlink-alias.txt sample.txt input.txt moved.txt input-link hard-link mode.txt wc.txt stat-file.txt .stat-hidden touch-created.txt touch-one.txt touch-two.txt touch-reference.txt touch-reference-target.txt touch-symlink.txt touch-symlink-target.txt touch-dangling-link.txt touch-dangling-target.txt ./-touch-leading
    "$BIN" rm stat-hidden-dir/.nested-hidden stat-hidden-dir/visible
    "$BIN" rmdir mkdir-symlink-target/child
    "$BIN" rm mkdir-symlink-parent
    "$BIN" rmdir mkdir-symlink-target
    "$BIN" rmdir stat-hidden-dir
    "$BIN" rmdir .stat-hidden-dir
    if "$BIN" rm missing-file; then
        printf 'rm succeeded for a missing file\n' >&2
        exit 1
    fi
    if "$BIN" cat missing-file >/dev/null 2>&1; then
        printf 'cat succeeded for a missing file\n' >&2
        exit 1
    fi
)

sleep 30 &
child_pid=$!
"$BIN" kill "$child_pid"
wait "$child_pid" 2>/dev/null || true
printf 'Flatcore Linux smoke tests passed.\n'
