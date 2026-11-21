# shellcheck shell=bash
#==============================================================================
# Git-Hilfsfunktionen
#==============================================================================

__git_require_repo() {
    if ! git rev-parse --git-dir >/dev/null 2>&1; then
        __error 'Not a git repository'
        return 1
    fi
}

# Geaenderte und neue Dateien auswaehlen und stagen.
git_add() {
    __git_require_repo || return
    git ls-files -m -o --exclude-standard \
        | fzf -m --preview 'git diff --color=always -- {} | head -500' \
        | xargs -r git add --
}

# .gitignore-Vorlage von gitignore.io (Toptal) holen.
gitignore() {
    local api='https://www.toptal.com/developers/gitignore/api'
    if [ -z "${1:-}" ] || [ "$1" = '-h' ] || [ "$1" = '--help' ]; then
        echo 'Available formats:'
        curl -fsSL "${api}/list" | tr ',' '\n' | column --fillrows
        echo 'Use with: gitignore <comma separated list of templates> > .gitignore'
        return
    fi
    local IFS=,
    curl -fsSL --write-out '\n' "${api}/$*"
}

# Fuer jeden Remote-Branch einen lokalen Tracking-Branch anlegen, dann alles holen.
git_pull_all() {
    __git_require_repo || return
    local remote
    git for-each-ref --format='%(refname:short)' 'refs/remotes/origin/*' | while read -r remote; do
        [ "${remote}" = 'origin' ] || [ "${remote}" = 'origin/HEAD' ] && continue
        git show-ref --verify --quiet "refs/heads/${remote#origin/}" \
            || git branch --track "${remote#origin/}" "${remote}"
    done
    git fetch --all --tags --prune --prune-tags
    git pull --all
}

# Lokale Branches ohne Upstream oder mit geloeschtem Upstream aufraeumen.
git_prune_all() {
    __git_require_repo || return
    echo 'Fetching latest information from remote...'
    git fetch --all --prune --tags

    local current branch upstream track branch_type
    local -a candidates=()
    current=$(git branch --show-current)
    while IFS=' ' read -r branch upstream track; do
        [ "${branch}" = "${current}" ] && continue
        if [ -z "${upstream}" ]; then
            candidates+=("${branch}|local only, no remote")
        elif [ "${track}" = '[gone]' ]; then
            candidates+=("${branch}|remote counterpart was deleted")
        fi
    done < <(git for-each-ref --format='%(refname:short) %(upstream:short) %(upstream:track)' refs/heads/)

    if [ "${#candidates[@]}" -eq 0 ]; then
        echo 'No branches found that are either local-only or have deleted remotes.'
        return 0
    fi

    echo "Found ${#candidates[@]} branch(es) to process:"
    echo '----------------------------------------'
    local entry
    for entry in "${candidates[@]}"; do
        branch=${entry%%|*}
        branch_type=${entry#*|}
        echo "Branch: ${branch} (${branch_type})"
        if __confirm 'Delete this branch?'; then
            if git branch -d -- "${branch}"; then
                echo "Branch '${branch}' deleted."
            elif __confirm 'Could not delete with -d (safe delete). Force delete with -D?'; then
                git branch -D -- "${branch}" && echo "Branch '${branch}' force deleted."
            else
                echo "Skipping force deletion of branch '${branch}'."
            fi
        else
            echo "Skipping branch '${branch}'."
        fi
        echo '----------------------------------------'
    done
}

# Branch per fzf wechseln; bei lokalen Aenderungen vorher fragen.
git_switch() {
    __git_require_repo || return
    local stashed=false choice branch

    if ! git diff --quiet || ! git diff --cached --quiet; then
        echo 'Uncommitted changes detected. Please choose:'
        echo '1) Stash changes and switch branch (they will be reapplied)'
        echo '2) Keep changes and try to switch branch (may fail if conflicts exist)'
        echo '3) Cancel'
        printf 'Enter choice [1-3]: '
        read -r choice
        case "${choice}" in
            1) git stash push -m 'Auto-stash before switching branch' || return; stashed=true ;;
            2) ;;
            *) echo 'Operation cancelled'; return 1 ;;
        esac
    fi

    branch=$(git for-each-ref --format='%(refname:short)' refs/heads refs/remotes/origin \
        | sed 's#^origin/##' | grep -vx -e origin -e HEAD | sort -u | fzf)
    [ -n "${branch}" ] || return 1

    if git show-ref --verify --quiet "refs/heads/${branch}"; then
        git switch -- "${branch}" || return
    else
        git switch -c "${branch}" --track "origin/${branch}" || return
    fi
    echo "Switched to branch: ${branch}"

    if [ "${stashed}" = true ]; then
        echo 'Reapplying stashed changes...'
        if ! git stash pop; then
            __warning 'There were conflicts when reapplying your changes.'
            __warning "Your changes are still in the stash. Resolve conflicts and run 'git stash pop' manually."
        fi
    fi
}

# Commit nach Conventional Commits: https://www.conventionalcommits.org/
git_commit() {
    __git_require_repo || return
    if git diff --cached --quiet; then
        echo "No staged changes found. Did you forget to 'git add' your files?"
        return 1
    fi

    local types type scope message final_message
    types="feat       │ Features - A new feature
fix        │ Bug Fixes - A bug fix
docs       │ Documentation - Documentation only changes
style      │ Styles - Changes that do not affect the meaning of the code
refactor   │ Code Refactoring - A code change that neither fixes a bug nor adds a feature
perf       │ Performance Improvements - A code change that improves performance
test       │ Tests - Adding missing tests or correcting existing tests
build      │ Builds - Changes that affect the build system or external dependencies
ci         │ Continuous Integration - Changes to CI configuration files and scripts
chore      │ Chores - Other changes that don't modify src or test files
revert     │ Reverts - Reverts a previous commit"

    type=$(printf '%s\n' "${types}" | fzf --delimiter='│' --with-nth=1,2 | awk '{print $1}')
    if [ -z "${type}" ]; then
        echo 'No type selected. Commit cancelled.'
        return 1
    fi

    printf '\nStaged changes:\n'
    git diff --cached --stat
    printf '\nEnter scope (optional, press enter to skip): '
    read -r scope
    printf 'Enter commit message: '
    read -r message
    if [ -z "${message}" ]; then
        echo 'No commit message provided. Commit cancelled.'
        return 1
    fi

    final_message="${type}${scope:+(${scope})}: ${message}"
    printf '\nFinal commit message:\n%s\n' "${final_message}"
    if __confirm 'Proceed with commit?'; then
        git commit -m "${final_message}"
    else
        echo 'Commit cancelled.'
        return 1
    fi
}

# Branch nach Schema <typ>/<ticket>-<beschreibung> anlegen.
git_branch() {
    __git_require_repo || return

    local types type ticket description branch_name
    types="build      │ New build system features or external dependencies
chore      │ Routine tasks and maintenance
ci         │ CI/CD changes
docs       │ Documentation updates
feat       │ New feature development
fix        │ Fix a bug in development
perf       │ Performance Improvements
refactor   │ Code refactoring
revert     │ Reverting previous changes
style      │ Code style changes
test       │ Test new features or fixes"

    type=$(printf '%s\n' "${types}" | fzf --delimiter='│' --with-nth=1,2 | awk '{print $1}')
    if [ -z "${type}" ]; then
        echo 'No type selected. Branch creation cancelled.'
        return 1
    fi

    printf 'Enter ticket number (optional, press enter to skip): '
    read -r ticket
    printf 'Enter branch description (required, use-kebab-case): '
    read -r description
    if [ -z "${description}" ]; then
        echo 'No description provided. Branch creation cancelled.'
        return 1
    fi

    description=$(printf '%s' "${description}" | tr '[:upper:]' '[:lower:]' | tr ' ' '-')
    branch_name="${type}/${ticket:+${ticket}-}${description}"
    printf '\nBranch name will be:\n%s\n' "${branch_name}"
    __confirm 'Create branch?' || { echo 'Branch creation cancelled.'; return 1; }

    if git show-ref --verify --quiet "refs/heads/${branch_name}"; then
        __error "Branch '${branch_name}' already exists!"
        return 1
    fi
    git switch -c "${branch_name}" && echo "Created and switched to branch: ${branch_name}"
}
