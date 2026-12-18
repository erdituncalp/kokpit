#!/bin/bash
# Print the path of a new local repository. Never inherit the caller's Git index or hooks.
set -euo pipefail
umask 077
demo="$(mktemp -d "${TMPDIR:-/tmp}/KokpitDemo.XXXXXXXX")"
demo="$(cd "$demo" && pwd -P)"

demo_git() {
    env -i PATH=/usr/bin:/bin HOME="$demo" GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null \
        /usr/bin/git -C "$demo" -c core.hooksPath=/dev/null \
        -c user.name="Kokpit Demo" -c user.email="demo@example.invalid" "$@"
}

demo_git init -q --initial-branch=main --template=
cat > "$demo/count.sh" <<'SCRIPT'
#!/bin/bash
set -eu
cd "$(dirname "$0")"
awk '/^\[ \] / { n++ } END { print n + 0 }' tasks.txt
SCRIPT
chmod 700 "$demo/count.sh"
printf '%s\n' '[x] Open the project' '[ ] Run the counter' '[ ] Review the diff' > "$demo/tasks.txt"
demo_git add -- count.sh tasks.txt
demo_git commit -qm 'Add the task counter'
printf '%s\n' "$demo"
