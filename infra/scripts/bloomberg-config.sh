#!/usr/bin/env bash
# Edits the multi-jurisdiction deployment's configuration, which lives in S3 rather than in this
# repository (see tofu_root_modules/bloomberg/README.md):
#
#   s3://$TF_VAR_tofu_state_bucket/bloomberg-config/<jurisdiction>/jurisdiction-spec.yaml
#   s3://$TF_VAR_tofu_state_bucket/bloomberg-config/_shared/shared_settings.yaml
#
# Usage:
#   bloomberg-config.sh list
#   bloomberg-config.sh pull <jurisdiction|_shared>   # download to infra/.bloomberg-config/
#   bloomberg-config.sh push <jurisdiction|_shared>   # check and upload from infra/.bloomberg-config/
#   bloomberg-config.sh diff <jurisdiction|_shared>   # local copy against S3
#
# Needs TF_VAR_tofu_state_bucket (source tofu_root_modules/bloomberg/env.sh) and AWS credentials
# that may write bloomberg-config/: AWS_PROFILE, or BLOOMBERG_CONFIG_PROFILE to use a different
# profile from tofu's. The deployer role can only read it.
set -euo pipefail

prefix="bloomberg-config"
local_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/.bloomberg-config"
bucket="${TF_VAR_tofu_state_bucket:?Set TF_VAR_tofu_state_bucket (source tofu_root_modules/bloomberg/env.sh)}"
aws_args=(--region us-east-1)
if [[ -n "${BLOOMBERG_CONFIG_PROFILE:-}" ]]; then aws_args+=(--profile "$BLOOMBERG_CONFIG_PROFILE"); fi

usage() { sed -n '9,13p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//' >&2; exit 2; }

file_for() {
  if [[ "$1" == "_shared" ]]; then echo "_shared/shared_settings.yaml"
  elif [[ "$1" =~ ^[a-z][a-z0-9-]*[a-z0-9]$ && ${#1} -le 17 ]]; then echo "$1/jurisdiction-spec.yaml"
  else echo "Not a jurisdiction name (at most 17 lowercase letters, numbers and dashes) or _shared: $1" >&2; exit 2
  fi
}

check() { # <name> <local file>
  python3 - "$1" "$2" <<'PY'
import sys
try:
    import yaml
except ImportError:
    sys.exit("python3 needs PyYAML to check the file: pip3 install pyyaml")
name, path = sys.argv[1], sys.argv[2]
doc = yaml.safe_load(open(path))
if not isinstance(doc, dict):
    sys.exit(f"{path}: not a YAML mapping")
if name != "_shared" and doc.get("jurisdiction_name") != name:
    sys.exit(f"{path}: jurisdiction_name is {doc.get('jurisdiction_name')!r}, must be {name!r} (its directory)")
PY
}

cmd="${1:-}"; name="${2:-}"
case "$cmd" in
  list)
    aws "${aws_args[@]}" s3 ls --recursive "s3://$bucket/$prefix/"
    ;;
  pull)
    [[ -n "$name" ]] || usage
    f="$(file_for "$name")"
    mkdir -p "$local_dir/$(dirname "$f")"
    aws "${aws_args[@]}" s3 cp "s3://$bucket/$prefix/$f" "$local_dir/$f"
    echo "Edit $local_dir/$f, then: $0 push $name"
    ;;
  diff)
    [[ -n "$name" ]] || usage
    f="$(file_for "$name")"
    aws "${aws_args[@]}" s3 cp "s3://$bucket/$prefix/$f" - | diff -u --label "s3://$bucket/$prefix/$f" - --label "$local_dir/$f" "$local_dir/$f"
    ;;
  push)
    [[ -n "$name" ]] || usage
    f="$(file_for "$name")"
    [[ -f "$local_dir/$f" ]] || { echo "No $local_dir/$f; pull it first, or copy the example from tofu_root_modules/bloomberg/." >&2; exit 1; }
    check "$name" "$local_dir/$f"
    # text/yaml: the AWS provider only returns the body of text objects.
    aws "${aws_args[@]}" s3 cp --content-type text/yaml "$local_dir/$f" "s3://$bucket/$prefix/$f"
    ;;
  *) usage ;;
esac
