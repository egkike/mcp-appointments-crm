#!/usr/bin/env bash
# Test: scripts/check-personal-data.sh detects every class it claims to detect.
#
# Hermetic: each case builds a throwaway git repository and copies the guard
# plus its allowlist into it, so the test never reads this repository's tree.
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

run_case() { # name want_exit sample_line
  local name="$1" want="$2" sample="$3" sandbox got
  sandbox="$(mktemp -d)"

  git -C "$sandbox" init -q
  mkdir -p "$sandbox/scripts"
  cp "$SCRIPT" "$sandbox/scripts/check-personal-data.sh"
  cp "$ALLOWLIST" "$sandbox/scripts/personal-data-allowlist.txt"
  printf '%s\n' "$sample" > "$sandbox/sample.md"
  git -C "$sandbox" add -A >/dev/null 2>&1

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

# --- must be flagged: every class of real-world identifier -------------------
run_case 'argentine mobile number' 1 'owner: +5492617000123'
run_case 'rfc1918 10/8 address' 1 'host 10.42.7.9'
run_case 'rfc1918 172.16/12 address' 1 'host 172.20.5.4'
run_case 'tailscale cgnat address' 1 'host 100.101.102.103'
run_case 'rfc1918 192.168/16 address' 1 'host 192.168.44.55'
run_case 'absolute home path' 1 'db at /home/maria.perez/app.db'
run_case 'macOS home path' 1 'plist at /Users/maria.perez/Library/app.plist'

# --- must stay clean: sanctioned fixtures and loopback ----------------------
run_case 'sanctioned phone fixture' 0 'caller +5491100000000'
run_case 'sanctioned ip fixture' 0 'bind 192.168.1.1 and 10.0.0.1'
run_case 'sanctioned home account' 0 'HOME=/home/user and /Users/user'
run_case 'loopback address' 0 'curl --fail http://127.0.0.1:3001/healthz'
run_case 'ordinary prose' 0 'the owner phone is <owner-phone> over Tailscale'

printf '\n%s passed, %s failed\n' "$passed" "$failed"
[[ "$failed" -eq 0 ]]
