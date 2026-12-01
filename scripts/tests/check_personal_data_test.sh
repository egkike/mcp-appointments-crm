#!/usr/bin/env bash
# Test: scripts/check-personal-data.sh detects every class it claims to detect
# and refuses to report success when it cannot run the scan at all.
#
# Hermetic: each case builds a throwaway directory and copies the guard plus its
# allowlist into it, so the test never reads this repository's tree.
# Run: bash scripts/tests/check_personal_data_test.sh
set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SCRIPT="$REPO_ROOT/scripts/check-personal-data.sh"
ALLOWLIST="$REPO_ROOT/scripts/personal-data-allowlist.txt"

[[ -f "$SCRIPT" && -f "$ALLOWLIST" ]] || { echo "missing guard files under $REPO_ROOT" >&2; exit 2; }

passed=0
failed=0

ok()  { passed=$((passed + 1)); printf 'ok   %s\n' "$1"; }
bad() { failed=$((failed + 1)); printf 'FAIL %s\n' "$1"; }

# make_sandbox prints the path of a fresh directory holding the guard and its
# allowlist under scripts/, mirroring the repository layout.
make_sandbox() {
  local dir
  dir="$(mktemp -d)"
  mkdir -p "$dir/scripts"
  cp "$SCRIPT" "$dir/scripts/check-personal-data.sh"
  cp "$ALLOWLIST" "$dir/scripts/personal-data-allowlist.txt"
  printf '%s' "$dir"
}

expect() { # name want_exit sandbox
  local name="$1" want="$2" sandbox="$3" got
  bash "$sandbox/scripts/check-personal-data.sh" > "$sandbox/out.log" 2>&1
  got=$?
  if [[ "$got" == "$want" ]]; then
    ok "$name (exit $got)"
  else
    bad "$name (exit $got, want $want)"
    sed 's/^/     /' "$sandbox/out.log"
  fi
  rm -rf "$sandbox"
}

scan_case() { # name want_exit sample_line
  local name="$1" want="$2" sample="$3" sandbox
  sandbox="$(make_sandbox)"
  git -C "$sandbox" init -q
  printf '%s\n' "$sample" > "$sandbox/sample.md"
  git -C "$sandbox" add -A >/dev/null 2>&1
  expect "$name" "$want" "$sandbox"
}

# --- must be flagged: every class of real-world identifier -------------------
scan_case 'argentine mobile number' 1 'owner: +5492617000123'
scan_case 'rfc1918 10/8 address' 1 'host 10.42.7.9'
scan_case 'rfc1918 172.16/12 address' 1 'host 172.20.5.4'
scan_case 'tailscale cgnat address' 1 'host 100.101.102.103'
scan_case 'rfc1918 192.168/16 address' 1 'host 192.168.44.55'
scan_case 'absolute home path' 1 'db at /home/maria.perez/app.db'
scan_case 'macOS home path' 1 'plist at /Users/maria.perez/Library/app.plist'

# --- must stay clean: sanctioned fixtures and loopback ----------------------
scan_case 'sanctioned phone fixture' 0 'caller +5491100000000'
scan_case 'sanctioned ip fixture' 0 'bind 192.168.1.1 and 10.0.0.1'
scan_case 'sanctioned home account' 0 'HOME=/home/user and /Users/user'
scan_case 'loopback address' 0 'curl --fail http://127.0.0.1:3001/healthz'
scan_case 'ordinary prose' 0 'the owner phone is <owner-phone> over Tailscale'

# --- fail closed: a scan that cannot run is never reported as clean --------
# A leak planted in a directory that is not a git worktree: the guard cannot
# enumerate anything, so it must refuse (exit 2) rather than print "clean".
not_git="$(make_sandbox)"
printf 'host 100.101.102.103\n' > "$not_git/sample.md"
expect 'refuses a non-git directory' 2 "$not_git"

# A git worktree with nothing of a scanned extension: empty list, no findings.
empty_list="$(make_sandbox)"
git -C "$empty_list" init -q
printf 'not a scanned extension\n' > "$empty_list/notes.bin"
git -C "$empty_list" add -A >/dev/null 2>&1
expect 'refuses an empty scan list' 2 "$empty_list"

printf '\n%s passed, %s failed\n' "$passed" "$failed"
[[ "$failed" -eq 0 ]]
