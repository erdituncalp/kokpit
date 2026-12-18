#!/bin/bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
work="$(mktemp -d /private/tmp/kokpit-demo-test.XXXXXXXX)"
trap 'rm -rf -- "$work"' EXIT
export TMPDIR="$work" HOME="$work" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE
demo="$("$root/Examples/create-demo.sh")"
[[ "$demo" == "$work"/KokpitDemo.* ]]
cd "$demo"
[[ -z "$(git remote)" && -z "$(git status --porcelain)" ]]
[[ "$(./count.sh)" == 2 ]]
printf '%s\n' '[ ] Write a test' >> tasks.txt
[[ "$(./count.sh)" == 3 ]]
[[ "$(git diff --numstat)" == $'1\t0\ttasks.txt' ]]
git diff --check
echo "Demo passed"
