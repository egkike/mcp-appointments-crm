#!/usr/bin/env bash
# Personal-data guard — keeps real personal identifiers out of tracked files.
#
# This repository is public, so three classes of real-world personal data must
# never reach a tracked file:
#
#   1. Real-looking Argentine phone numbers   (+54 ...)
#   2. Private / overlay IPv4 addresses       (RFC1918, Tailscale CGNAT)
#   3. Absolute home-directory paths          (/home/<account>, /Users/<account>)
#
# Sanctioned fixtures (synthetic numbers, generic account names) live in
# scripts/personal-data-allowlist.txt, one exact token per line. Never add a
# real value there: replace the value in the document with a placeholder such
# as <owner-phone>, <homelab-tailscale-ip>, <homelab-vm>, <user> or <repo-root>.
#
# Findings are printed masked, so the check never republishes what it catches.
# This is a value scan, not a proof of absence: history already pushed to the
# remote stays reachable and needs a separate rewrite decision.
#
# Usage: scripts/check-personal-data.sh
# Exit:  0 clean · 1 findings · 2 internal error

set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)" || exit 2
cd "$ROOT" || exit 2

ALLOWLIST="scripts/personal-data-allowlist.txt"
SELF="scripts/check-personal-data.sh"
# The guard's own test spells out one concrete sample per class, so it carries
# the very patterns this scan rejects — same rationale as skipping this script,
# whose regexes are literals too. Its sandbox copies the real allowlist, so a
# sample added to the allowlist would make the owning case fail.
SELFTEST="scripts/tests/check_personal_data_test.sh"

if [[ ! -f "$ALLOWLIST" ]]; then
  echo "check-personal-data: missing $ALLOWLIST" >&2
  exit 2
fi

declare -A ALLOWED=()
while IFS= read -r raw || [[ -n "$raw" ]]; do
  entry="${raw%%#*}"
  entry="${entry//[[:space:]]/}"
  [[ -z "$entry" ]] && continue
  ALLOWED["$entry"]=1
done < "$ALLOWLIST"

mask_phone() {
  local value="$1" head=4 tail=2 pad
  (( ${#value} <= head + tail )) && { printf '%s' '########'; return; }
  pad=$(printf '%*s' "$(( ${#value} - head - tail ))" '' | tr ' ' '#')
  printf '%s%s%s' "${value:0:head}" "$pad" "${value: -tail}"
}

mask_ip() {
  local ip="$1" a b _c _d
  IFS=. read -r a b _c _d <<< "$ip"
  printf '%s.%s.#.#' "$a" "$b"
}

mask_path() {
  local path="$1" root account
  root="/$(cut -d/ -f2 <<< "$path")"
  account="$(cut -d/ -f3 <<< "$path")"
  printf '%s/<account:%s>…' "$root" "${account:0:1}"
}

FILELIST="$(mktemp)" || exit 2
TRACKED="$(mktemp)" || exit 2
trap 'rm -f "$FILELIST" "$TRACKED"' EXIT

# Fail closed: a guard that cannot enumerate the tree must never report clean.
# `set -u` without `-e` would let a failing `git ls-files` leave an empty list
# and exit 0, which turns every future run into a silent no-op. The raw list is
# staged in a file, never a shell variable: command substitution drops NUL
# bytes, which would fuse every path into one unusable line.
if ! git ls-files -z 2>/dev/null > "$TRACKED"; then
  echo "check-personal-data: git ls-files failed in $ROOT — refusing to report clean" >&2
  exit 2
fi
if [[ ! -s "$TRACKED" ]]; then
  echo "check-personal-data: no tracked files in $ROOT — refusing to report clean" >&2
  exit 2
fi

tr '\0' '\n' < "$TRACKED" \
  | grep -E '\.(md|markdown|go|sh|ya?ml|json|tmpl|txt|service|plist|toml|editorconfig)$' \
  | grep -vE "^(go\.sum|${SELF}|${SELFTEST}|${ALLOWLIST})$" > "$FILELIST"

if [[ ! -s "$FILELIST" ]]; then
  echo "check-personal-data: scanned no file in $ROOT — refusing to report clean" >&2
  exit 2
fi

findings=0

report() { # file line kind masked_value
  printf '%s:%s: personal %s [%s]\n' "$1" "$2" "$3" "$4"
  findings=$((findings + 1))
}

while IFS= read -r file; do
  [[ -f "$file" ]] || continue

  # 1. Argentine phone numbers: +54 followed by 9-15 digits, spaces or dashes.
  while IFS=: read -r line token; do
    [[ -z "${token:-}" ]] && continue
    normalized="$(printf '%s' "$token" | tr -cd '0-9+')"
    digits="${normalized#+}"
    [[ "$digits" =~ ^[0-9]{9,15}$ ]] || continue
    [[ -n "${ALLOWED[phone:$normalized]:-}" ]] && continue
    report "$file" "$line" "phone" "$(mask_phone "$normalized")"
  done < <(grep -noE '\+54[0-9][0-9 ()-]{7,16}[0-9]' "$file" 2>/dev/null)

  # 2. RFC1918 and Tailscale CGNAT (100.64.0.0/10) addresses. Each alternative
  #    spells out its own octet count: a shared suffix would produce a
  #    five-octet pattern for the two-octet prefixes (172.16/12, 100.64/10) and
  #    never match them at all.
  while IFS=: read -r line token; do
    [[ -z "${token:-}" ]] && continue
    ip="$(printf '%s' "$token" | sed 's/^[^0-9]*//')"
    [[ -n "${ALLOWED[ip:$ip]:-}" ]] && continue
    report "$file" "$line" "private-ip" "$(mask_ip "$ip")"
  done < <(grep -noE '(^|[^0-9.])(192\.168\.[0-9]{1,3}\.[0-9]{1,3}|10\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}|172\.(1[6-9]|2[0-9]|3[01])\.[0-9]{1,3}\.[0-9]{1,3}|100\.(6[4-9]|[7-9][0-9]|1[01][0-9]|12[0-7])\.[0-9]{1,3}\.[0-9]{1,3})' "$file" 2>/dev/null)

  # 3. Absolute home-directory paths.
  while IFS=: read -r line token; do
    [[ -z "${token:-}" ]] && continue
    path="$(printf '%s' "$token" | sed 's/^[^/]*//')"
    account="$(cut -d/ -f3 <<< "$path")"
    [[ -n "${ALLOWED[home:$account]:-}" ]] && continue
    report "$file" "$line" "home-path" "$(mask_path "$path")"
  done < <(grep -noE '(^|[^A-Za-z0-9._/-])/(home|Users)/[A-Za-z0-9._-]+' "$file" 2>/dev/null)

done < "$FILELIST"

if (( findings > 0 )); then
  printf '\ncheck-personal-data: %d finding(s)\n' "$findings" >&2
  cat >&2 <<'EOF'
Replace each value with a placeholder: <owner-phone>, <homelab-tailscale-ip>,
<homelab-vm>, <user>, <repo-root>. Synthetic fixtures belong in
scripts/personal-data-allowlist.txt — never a real value.
EOF
  exit 1
fi

echo "check-personal-data: clean"
exit 0
