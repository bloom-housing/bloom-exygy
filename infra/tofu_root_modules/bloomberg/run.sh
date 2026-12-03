#!/usr/bin/env bash
# Runs a tofu command once per jurisdiction, each against its own state file.
#
# Usage:
#   ./run.sh <tofu command> [jurisdiction ...] [-- extra tofu args]
#
# Examples:
#   ./run.sh plan                    # every spec sheet in ../clients
#   ./run.sh plan bloom-dev          # just bloom-dev
#   ./run.sh apply bloom-dev -- -auto-approve
#
# Each jurisdiction gets its own .terraform data directory, so switching between them never needs
# `tofu init -reconfigure` and can't accidentally point one jurisdiction at another's state.
set -euo pipefail

cd "$(dirname "$0")"

if [[ $# -lt 1 ]]; then
  sed -n '4,10p' "$0" >&2
  exit 1
fi

cmd=$1
shift

jurisdictions=()
while [[ $# -gt 0 && $1 != "--" ]]; do
  jurisdictions+=("$1")
  shift
done
[[ ${1:-} == "--" ]] && shift

if [[ ${#jurisdictions[@]} -eq 0 ]]; then
  for spec in ../clients/*.yaml; do
    jurisdictions+=("$(basename "$spec" .yaml)")
  done
fi

for jurisdiction in "${jurisdictions[@]}"; do
  echo "==> ${jurisdiction}: tofu ${cmd} $*"
  export TF_VAR_jurisdiction="$jurisdiction"
  export TF_DATA_DIR=".terraform/jurisdictions/${jurisdiction}"
  tofu init -input=false
  tofu "$cmd" "$@"
done
