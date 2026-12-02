#!/usr/bin/env bash
# Tests for notices.sh, the media pack's third-party notices. No build, docker or network needed.
#
#   bash ffmpeg/tests/notices_test.sh
#
# Fixtures are small fake source trees and one .tar.xz shaped like the build tooling's download
# cache (members named ./<path>). The last test reads the real notices.txt and allowlist.txt.
set -u
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
LIB=$HERE/../notices.sh
T=$(mktemp -d)
trap 'rm -rf -- "$T"' EXIT
fails=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1" >&2; fails=$((fails + 1)); }

mkdir -p "$T/src/alpha" "$T/src/beta/sub" "$T/arch/gamma" "$T/arch/empty"
echo "alpha licence text" > "$T/src/alpha/COPYING"
echo "beta main licence" > "$T/src/beta/LICENSE"
echo "beta third-party licence" > "$T/src/beta/sub/LICENSE"
echo "gamma licence text" > "$T/arch/gamma/COPYING"
echo "not a licence" > "$T/arch/empty/README"
tar -C "$T/arch/gamma" -cJf "$T/gamma.tar.xz" .
tar -C "$T/arch/empty" -cJf "$T/empty.tar.xz" .
cat > "$T/list" <<'EOF'
# stage | licence | licence files in its source
alpha | GPL-2.0-or-later | COPYING
beta  | BSD-3-Clause     | LICENSE sub/LICENSE

gamma | MIT              | COPYING
tools | -                | -
EOF
printf 'alpha\nbeta\n# a comment\ngamma\ntools\n' > "$T/allow"

# write_notices with the fixture list and allowlist; stderr goes to $T/err.
run() {
    (
        # shellcheck disable=SC2034  # read by notices.sh, sourced below
        NOTICES_LIST=$T/list
        # shellcheck disable=SC2034
        NOTICES_ALLOWLIST=${ALLOW:-$T/allow}
        # shellcheck source=../notices.sh
        source "$LIB"
        write_notices "$@"
    ) 2> "$T/err"
}

# 1. Every listed file's full text lands in the notices, from folders and from archives.
if run "$T/out1" "test pack" alpha="$T/src/alpha" beta="$T/src/beta" gamma="$T/gamma.tar.xz" \
    && grep -q "alpha licence text" "$T/out1" \
    && grep -q "beta main licence" "$T/out1" \
    && grep -q "beta third-party licence" "$T/out1" \
    && grep -q "gamma licence text" "$T/out1" \
    && grep -q "test pack" "$T/out1" \
    && grep -q "sub/LICENSE" "$T/out1"; then
    ok "writes every listed licence text, from a folder and from an archive"
else
    bad "writes every listed licence text ($(cat "$T/err"))"
fi

# 2. The index names each component with its licence, in the order given.
if grep -E -q '^  alpha +GPL-2.0-or-later$' "$T/out1" \
    && grep -E -q '^  gamma +MIT$' "$T/out1" \
    && [ "$(grep -n -E '^  (alpha|beta|gamma) ' "$T/out1" | cut -d: -f2 | awk '{print $1}' | tr '\n' ' ')" = "alpha beta gamma " ]; then
    ok "index lists each component and its licence, in order"
else
    bad "index lists each component and its licence"
fi

# 3. A build-only stage ("-") is accepted and left out of the notices.
if run "$T/out3" "test pack" alpha="$T/src/alpha" tools="$T/src/beta" \
    && ! grep -q -E '^  tools ' "$T/out3" && ! grep -q "beta main licence" "$T/out3"; then
    ok "a build-only stage is left out"
else
    bad "a build-only stage is left out ($(cat "$T/err"))"
fi

# 4. A listed file missing from a folder fails, names the file, and writes nothing.
mkdir -p "$T/src/beta-half"
cp "$T/src/beta/LICENSE" "$T/src/beta-half/"
if ! run "$T/out4" "test pack" alpha="$T/src/alpha" beta="$T/src/beta-half" \
    && [ ! -e "$T/out4" ] && grep -q "sub/LICENSE" "$T/err" && grep -q "beta" "$T/err"; then
    ok "a missing licence file in a folder fails and writes nothing"
else
    bad "a missing licence file in a folder fails and writes nothing"
fi

# 5. A listed file missing from an archive fails the same way.
if ! run "$T/out5" "test pack" gamma="$T/empty.tar.xz" \
    && [ ! -e "$T/out5" ] && grep -q "COPYING" "$T/err" && grep -q "gamma" "$T/err"; then
    ok "a missing licence file in an archive fails and writes nothing"
else
    bad "a missing licence file in an archive fails and writes nothing"
fi

# 6. A stage the list does not know fails.
if ! run "$T/out6" "test pack" delta="$T/src/alpha" && [ ! -e "$T/out6" ] && grep -q "delta" "$T/err"; then
    ok "a stage with no line in the list fails"
else
    bad "a stage with no line in the list fails"
fi

# 7. A stage the allowlist keeps but the list does not know fails, even when it is not given.
cp "$T/allow" "$T/allow7"
echo "epsilon" >> "$T/allow7"
if ! ALLOW=$T/allow7 run "$T/out7" "test pack" alpha="$T/src/alpha" \
    && [ ! -e "$T/out7" ] && grep -q "epsilon" "$T/err"; then
    ok "an allowlist stage with no line in the list fails"
else
    bad "an allowlist stage with no line in the list fails"
fi

# 8. A source that is neither a folder nor an archive fails.
if ! run "$T/out8" "test pack" alpha="$T/nowhere" && [ ! -e "$T/out8" ] && grep -q "nowhere" "$T/err"; then
    ok "a missing source fails"
else
    bad "a missing source fails"
fi

# 9. The real list: a line for every stage the real allowlist keeps and for ffmpeg itself, each
#    with a licence and files (or "-" for both).
if (
    unset NOTICES_LIST NOTICES_ALLOWLIST
    # shellcheck source=../notices.sh
    source "$LIB"
    notices_check && [ -n "$(notices_line ffmpeg)" ]
) 2> "$T/err"; then
    ok "the real notices.txt covers allowlist.txt and ffmpeg"
else
    bad "the real notices.txt covers allowlist.txt and ffmpeg ($(cat "$T/err"))"
fi

# 10. A file named with a line range reproduces only those lines (a header's licence comment).
printf 'line one\nline two\nline three\n' > "$T/src/alpha/header.h"
cat > "$T/list10" <<'EOF'
alpha | MIT | COPYING header.h:2-3
EOF
if (
    # shellcheck disable=SC2034  # read by notices.sh, sourced below
    NOTICES_LIST=$T/list10
    # shellcheck disable=SC2034
    NOTICES_ALLOWLIST=$T/allow10
    printf 'alpha\n' > "$T/allow10"
    # shellcheck source=../notices.sh
    source "$LIB"
    write_notices "$T/out10" "test pack" alpha="$T/src/alpha"
) 2> "$T/err" && grep -q "line two" "$T/out10" && grep -q "line three" "$T/out10" \
    && ! grep -q "line one" "$T/out10" && grep -q -- "--- alpha/header.h (lines 2-3)" "$T/out10"; then
    ok "a file with a line range reproduces only those lines"
else
    bad "a file with a line range reproduces only those lines ($(cat "$T/err"))"
fi

# 11. The stages a pack keeps: a line's conditions name the targets and the pack kinds it is kept
#     for; a line without them is kept everywhere. An unknown condition fails.
STAGES=$HERE/../stages.sh
cat > "$T/allow11" <<'EOF'
# a comment
zlib
x264
x265 hevc
amf win64
odd linux64 hevc
EOF
stages() { (
    set -o pipefail
    # shellcheck source=../stages.sh
    source "$STAGES"
    kept_stages "$1" "$2" "$T/allow11" | tr '\n' ' '
) 2> "$T/err"; }
if [ "$(stages win64 media)" = "zlib x264 amf " ] \
    && [ "$(stages win64 hevc)" = "zlib x264 x265 amf " ] \
    && [ "$(stages linux64 media)" = "zlib x264 " ] \
    && [ "$(stages linux64 hevc)" = "zlib x264 x265 odd " ] \
    && [ "$(stages macos hevc)" = "zlib x264 x265 " ]; then
    ok "a stage is kept for the targets and pack kinds its line names"
else
    bad "a stage is kept for the targets and pack kinds its line names ($(cat "$T/err"))"
fi
printf 'zlib\nx265 hevcc\n' > "$T/allow11"
kept_raw() { (
    # shellcheck source=../stages.sh
    source "$STAGES"
    kept_stages "$@"
) 2> /dev/null; }
if ! stages win64 media > /dev/null && grep -q "hevcc" "$T/err" \
    && ! kept_raw win32 media "$T/allow11" && ! kept_raw win64 big "$T/allow11"; then
    ok "an unknown condition, target or kind fails"
else
    bad "an unknown condition, target or kind fails"
fi

# 12. The real allowlist: x265 is the HEVC pack's alone, on every target; the drivers' encoder
#     headers are the Windows pack's alone.
real() { (
    # shellcheck source=../stages.sh
    source "$STAGES"
    kept_stages "$1" "$2" | tr '\n' ' '
) 2> "$T/err"; }
has() { case " $1" in *" $2 "*) return 0 ;; esac; return 1; }
ok12=1
for target in win64 linux64 macos; do
    has "$(real "$target" media)" x265 && ok12=0
    has "$(real "$target" hevc)" x265 || ok12=0
    for s in ffnvcodec amf onevpl; do
        if [ "$target" = win64 ]; then
            has "$(real "$target" media)" "$s" || ok12=0
            has "$(real "$target" hevc)" "$s" || ok12=0
        else
            has "$(real "$target" media)" "$s" && ok12=0
        fi
    done
done
if [ "$ok12" = 1 ]; then
    ok "x265 is the HEVC pack's alone; the drivers' encoders are the Windows pack's"
else
    bad "x265 is the HEVC pack's alone; the drivers' encoders are the Windows pack's ($(cat "$T/err"))"
fi

# 13. The Windows variant turns on the drivers' H.265 encoders (and the Direct3D 11 device QSV
#     needs); the Linux variant does not.
WIN=$HERE/../variants/win64-knaif.sh
LNX=$HERE/../variants/linux64-knaif.sh
if grep -q -- "--enable-nvenc" "$WIN" && grep -q -- "--enable-d3d11va" "$WIN" \
    && ! grep -q -- "--enable-nvenc" "$LNX"; then
    ok "the Windows variant turns on the drivers' encoders, and Linux's does not"
else
    bad "the Windows variant turns on the drivers' encoders, and Linux's does not"
fi

# 14. The notices say why the pack is GPL from what it holds, and an HEVC pack says that patent
#     licences are the user's.
if run "$T/out14" "test pack" alpha="$T/src/alpha" \
    && grep -q "because it includes x264\." "$T/out14" && ! grep -q -i "patent licen" "$T/out14"; then
    ok "a pack without x265 names x264 only"
else
    bad "a pack without x265 names x264 only ($(cat "$T/err"))"
fi
printf 'x265 | GPL-2.0-or-later | COPYING\n' >> "$T/list"
printf 'x265\n' >> "$T/allow"
if run "$T/out15" "test pack" alpha="$T/src/alpha" x265="$T/src/alpha" \
    && grep -q "because it includes x264 and x265\." "$T/out15" \
    && grep -q -i "patent licences .* are the user's responsibility" "$T/out15"; then
    ok "an HEVC pack names x265 and leaves patent licences to the user"
else
    bad "an HEVC pack names x265 and leaves patent licences to the user ($(cat "$T/err"))"
fi

[ "$fails" = 0 ] && echo "all passed" || { echo "$fails failed" >&2; exit 1; }
