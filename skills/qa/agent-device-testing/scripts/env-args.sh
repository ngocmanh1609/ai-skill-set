#!/usr/bin/env bash
# Usage: env-args.sh ENV_FILE ROLE
# Prints agent-device -e arguments, one argv token per line.
# ENV_FILE is absolute or relative to the repo root.
# PREFIX_FIELD for this role becomes FIELD. A shared key has no "_" in its name.
# Keys for other roles are skipped.
set -euo pipefail
ENV_FILE="${1:?usage: env-args.sh ENV_FILE ROLE}"
ROLE="${2:?usage: env-args.sh ENV_FILE ROLE}"
[[ "$ENV_FILE" == /* ]] || ENV_FILE="$(git rev-parse --show-toplevel)/$ENV_FILE"
set -a
source "$ENV_FILE"
set +a
while IFS= read -r line || [[ -n "$line" ]]; do
  [[ "$line" == \#* || -z "$line" ]] && continue
  key="${line%%=*}"
  if [[ "$key" == "${ROLE}_"* ]]; then
    printf '%s\n' -e "${key#"${ROLE}_"}=${!key}"
  elif [[ "$key" != *_* ]]; then
    printf '%s\n' -e "${key}=${!key}"
  fi
done < "$ENV_FILE"
