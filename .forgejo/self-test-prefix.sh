#!/usr/bin/env bash
# In a generated repo: role-var-prefix must report exactly the bad names of self-test-prefix.yml.
# Usage: self-test-prefix.sh <the role's tasks directory> <the role's prefix>
set -euo pipefail
fixture="$(dirname "$(realpath "$0")")/self-test-prefix.yml"
sed "s/PREFIX_/$2/g" "$fixture" > "$1/self_test_prefix.yml"
trap 'rm -f "$1/self_test_prefix.yml"' EXIT
out="$(uv run ansible-lint --offline --nocolor -f pep8 "$1/self_test_prefix.yml" 2>&1 || true)"
found="$(grep -oP 'role-var-prefix: \K\S+' <<<"$out" | LC_ALL=C sort || true)"
wanted="$(printf '%s\n' _bad_inside bad_block bad_fact bad_register bad_rescue bad_vars)"
if [ "$found" != "$wanted" ]; then
  echo "role-var-prefix reported:"; echo "${found:-nothing}"; echo "it should report:"; echo "$wanted"; echo "$out"
  exit 1
fi
echo "role-var-prefix reported exactly the bad names"
