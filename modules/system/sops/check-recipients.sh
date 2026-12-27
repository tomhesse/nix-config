#!/usr/bin/env bash
set -euo pipefail

status=0

for file in "$@"; do
  while read -r recipient; do
    case "$recipient" in
      age1pq1* | age1tagpq1*) ;;
      *)
        echo "$file: ${recipient:0:20}… is not a post-quantum age recipient" >&2
        status=1
        ;;
    esac
  done < <(grep -oE '\bage1[0-9a-z]+' "$file" || true)

  if grep -qE '^\s*(-\s*)?(pgp|fp):' "$file"; then
    echo "$file: has a PGP recipient" >&2
    status=1
  fi
done

exit "$status"
