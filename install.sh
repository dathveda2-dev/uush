#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PREFIX="${HOME}/.local"
PORTABLE=0
NO_BUILD=0
ZIG_BIN="zig"
MIN_ZIG="0.17.1"

usage() {
    cat <<EOF
Usage: $(basename "$0") [OPTIONS]

Build and install uush and its manpage (uush(1)).

Options:
  --prefix DIR   Install prefix (default: \${HOME}/.local)
  --portable     Build a portable x86_64-linux binary instead of native CPU
  --zig PATH     Path to the Zig compiler binary (default: zig)
  --no-build     Skip building and install prebuilt zig-out/bin/uush
  -h, --help     Show this help message and exit

This installer never modifies ~/.bashrc, ~/.zshrc, or other shell startup files.
EOF
}

version_ge() {
    local actual="$1"
    local required="$2"
    # Strip pre-release/build suffixes (e.g. 0.17.1-dev.12+abc -> 0.17.1)
    actual="${actual%%[-+]*}"
    local a_maj a_min a_pat r_maj r_min r_pat
    IFS='.' read -r a_maj a_min a_pat <<< "${actual}"
    IFS='.' read -r r_maj r_min r_pat <<< "${required}"
    a_maj="${a_maj:-0}"; a_min="${a_min:-0}"; a_pat="${a_pat:-0}"
    r_maj="${r_maj:-0}"; r_min="${r_min:-0}"; r_pat="${r_pat:-0}"

    if (( a_maj != r_maj )); then
        (( a_maj > r_maj ))
    elif (( a_min != r_min )); then
        (( a_min > r_min ))
    else
        (( a_pat >= r_pat ))
    fi
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --prefix)
            if [[ $# -lt 2 || -z "$2" ]]; then
                echo "error: --prefix requires a directory argument" >&2
                exit 1
            fi
            PREFIX="$2"
            shift 2
            ;;
        --portable)
            PORTABLE=1
            shift
            ;;
        --zig)
            if [[ $# -lt 2 || -z "$2" ]]; then
                echo "error: --zig requires a path argument" >&2
                exit 1
            fi
            ZIG_BIN="$2"
            shift 2
            ;;
        --no-build)
            NO_BUILD=1
            shift
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            echo "error: unknown option: $1" >&2
            usage >&2
            exit 1
            ;;
    esac
done

BIN_SRC="${SCRIPT_DIR}/zig-out/bin/uush"
MAN_SRC="${SCRIPT_DIR}/man/uush.1"

if [[ "${NO_BUILD}" -eq 0 ]]; then
    if ! command -v "${ZIG_BIN}" >/dev/null 2>&1; then
        echo "error: Zig compiler not found (${ZIG_BIN}). Install Zig ${MIN_ZIG}+ or pass --zig PATH." >&2
        exit 1
    fi

    ZIG_VER="$("${ZIG_BIN}" version)"
    if ! version_ge "${ZIG_VER}" "${MIN_ZIG}"; then
        echo "error: Zig ${MIN_ZIG}+ is required, found ${ZIG_VER} (${ZIG_BIN})." >&2
        exit 1
    fi

    BUILD_ARGS=(-Doptimize=ReleaseFast)
    if [[ "${PORTABLE}" -eq 1 ]]; then
        BUILD_ARGS+=(-Dtarget=x86_64-linux)
    fi

    echo "Building uush with ${ZIG_BIN} (${ZIG_VER}): ${ZIG_BIN} build ${BUILD_ARGS[*]}"
    (cd "${SCRIPT_DIR}" && "${ZIG_BIN}" build "${BUILD_ARGS[@]}")
fi

if [[ ! -f "${BIN_SRC}" ]]; then
    echo "error: built binary not found at ${BIN_SRC}" >&2
    exit 1
fi

if [[ ! -f "${MAN_SRC}" ]]; then
    echo "error: manpage not found at ${MAN_SRC}" >&2
    exit 1
fi

install -Dm755 "${BIN_SRC}" "${PREFIX}/bin/uush"
install -Dm644 "${MAN_SRC}" "${PREFIX}/share/man/man1/uush.1"

echo "Installed uush to ${PREFIX}/bin/uush"
echo "Installed manpage to ${PREFIX}/share/man/man1/uush.1"

echo
case ":${PATH:-}:" in
    *":${PREFIX}/bin:"*) ;;
    *)
        echo "Add uush to your PATH (in your shell profile):"
        echo "  export PATH=\"${PREFIX}/bin:\$PATH\""
        echo
        ;;
esac

echo "To view the manpage (if ${PREFIX}/share/man is not in your MANPATH):"
echo "  export MANPATH=\"${PREFIX}/share/man:\${MANPATH:-}\""
echo "  man uush"
echo
echo "Optional starter config:"
echo "  cp \"${SCRIPT_DIR}/examples/uushrc.example\" ~/.uushrc"
