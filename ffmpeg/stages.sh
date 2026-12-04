# shellcheck shell=bash
# The stages a pack keeps, read from allowlist.txt. Sourced by build.sh, pack-notices.sh,
# sources.sh and build-macos.sh; written for macOS's own /bin/bash 3.2.
#
#   kept_stages <target> <kind> [allowlist]
#     target  win64 | linux64 | macos
#     kind    media (the default pack) | hevc (the HEVC pack: the media pack plus x265)
#
# An allowlist line is a stage name, then the conditions it is kept under, if any: target names
# (kept only for those targets) and pack kinds (kept only in those packs). A line without
# conditions is kept in every pack. `x265 hevc` is the HEVC pack's alone; `amf win64` the Windows
# packs'. An unknown condition, target or kind fails, so a typo never drops a stage silently.

STAGES_ALLOWLIST=${STAGES_ALLOWLIST:-$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/allowlist.txt}
STAGES_TARGETS="win64 linux64 macos"
STAGES_KINDS="media hevc"

kept_stages() {  # target kind [allowlist]
    local target=$1 kind=$2 list=${3:-$STAGES_ALLOWLIST}
    case " $STAGES_TARGETS " in *" $target "*) ;; *) echo "unknown target: $target" >&2; return 1 ;; esac
    case " $STAGES_KINDS " in *" $kind "*) ;; *) echo "unknown pack kind: $kind" >&2; return 1 ;; esac
    awk -v target="$target" -v kind="$kind" -v targets=" $STAGES_TARGETS " -v kinds=" $STAGES_KINDS " '
        { sub(/#.*/, ""); sub(/\r$/, "") }
        NF == 0 { next }
        {
            want_t = 0; want_k = 0; ok_t = 0; ok_k = 0
            for (i = 2; i <= NF; i++) {
                if (index(targets, " " $i " ")) { want_t = 1; if ($i == target) ok_t = 1 }
                else if (index(kinds, " " $i " ")) { want_k = 1; if ($i == kind) ok_k = 1 }
                else { print "allowlist: " $1 ": unknown condition " $i > "/dev/stderr"; bad = 1 }
            }
            if ((!want_t || ok_t) && (!want_k || ok_k)) kept[++n] = $1
        }
        END { if (bad) exit 1; for (i = 1; i <= n; i++) print kept[i] }
    ' "$list"
}
