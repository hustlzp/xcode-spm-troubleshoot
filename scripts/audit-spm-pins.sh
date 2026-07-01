#!/usr/bin/env bash
set -euo pipefail

repo="${1:-.}"

cd "$repo"

search_files() {
  local pattern="$1"
  local filename="$2"

  if command -v rg >/dev/null 2>&1; then
    rg -n "$pattern" . \
      --glob "$filename" \
      --glob '!.git/**' \
      --glob '!.build/**' \
      --glob '!DerivedData/**' \
      --glob '!Pods/**' \
      2>/dev/null || true
  else
    find . \
      \( -name .git -o -name .build -o -name DerivedData -o -name Pods \) -prune -o \
      -name "$filename" -type f -print0 |
      xargs -0 grep -nE "$pattern" 2>/dev/null || true
  fi
}

echo "== Swift package declarations =="
search_files 'branch:|revision:|exact:|from:|\.package' 'Package.swift'

echo
echo "== Package.resolved files =="
find . \
  \( -name .git -o -name .build -o -name DerivedData -o -name Pods \) -prune -o \
  -maxdepth 6 -name Package.resolved -print | sort

echo
echo "== Branch pins in Package.resolved =="
search_files '"branch"[[:space:]]*:' 'Package.resolved'

echo
echo "== Remote package identities in Package.resolved =="
search_files '"identity"[[:space:]]*:|"location"[[:space:]]*:|"revision"[[:space:]]*:|"version"[[:space:]]*:' 'Package.resolved'
