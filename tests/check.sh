#!/usr/bin/env bash
# Everything that has to pass before a commit. Used by the CI as well.
#
#   tests/check.sh [--lint | --texts | --tests]
#
# --lint checks the shell scripts, --texts the license headers and the English of the documentation,
# --tests runs tests/linux.sh. Without an option, all of them run. The PowerShell scripts have
# tests/windows.ps1, and tests/linux.sh explains what it needs.
set -euo pipefail
cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.."

need() {
    local tool missing=()
    for tool in "$@"; do
        command -v "${tool}" > /dev/null || missing+=("${tool}")
    done
    (( ${#missing[@]} == 0 )) || { printf 'The checks need: %s\n' "${missing[*]}" >&2; exit 1; }
}

lint() {
    need git shellcheck zsh
    echo '== Shell scripts'
    git ls-files -z '*.sh' | xargs -0 -n 1 bash -n
    sh -n linux/profile
    git ls-files -z linux/zshrc linux/zshenv linux/migrate.zsh | xargs -0 -n 1 zsh -n
    # ShellCheck does not know zsh.
    git ls-files -z '*.sh' linux/profile | xargs -0 shellcheck -x --severity=warning
}

texts() {
    need reuse vale
    echo '== License headers'
    reuse lint --lines
    echo '== Prose'
    vale --config .vale.ini --no-wrap README.md CONTRIBUTING.md RELEASING.md SECURITY.md AGENTS.md docs
}

tests() {
    need git gpg jq script zsh
    tests/linux.sh
}

case "${1:-}" in
    --lint) lint ;;
    --texts) texts ;;
    --tests) tests ;;
    '') lint; texts; tests ;;
    *) sed -n '2,8s/^# \{0,1\}//p' "${BASH_SOURCE[0]}" >&2; exit 2 ;;
esac
echo 'All checks passed.'
