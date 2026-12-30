#!/usr/bin/env bash
#==============================================================================
# Update the dotfiles to the newest signed release
#==============================================================================
# Switches only to a tag v* signed with one of the keys in
# keys/allowed-fingerprints. The key and the list come from the installed, already
# verified release, never from what was just downloaded. A new key therefore
# becomes valid only through a release that is still signed with an old one.
#
#   update.sh --now    check and update, with output
#   update.sh --auto   like --now, but silent and at most once per boot;
#                      results appear as a notice in the next shell
#   update.sh --first  first switch of a fresh clone to a release (from
#                      install.sh --release); trusts the key in the clone,
#                      so compare the fingerprint first
#
# Skipped when the checkout is on a branch instead of detached on a release tag,
# or has local changes: that is a development checkout.
#
#------------------------------------------------------------------------------
set -euo pipefail

DOTFILES_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
readonly DOTFILES_DIR
STATE_DIR="${XDG_STATE_HOME:-${HOME}/.local/state}/dotfiles"
readonly STATE_DIR

mode=''
case "${1:-}" in
    --now) mode=now ;;
    --auto) mode=auto ;;
    --first) mode=first ;;
    -h|--help) sed -n '2,20s/^# \{0,1\}//p' "${BASH_SOURCE[0]}"; exit 0 ;;
    *) printf 'Usage: %s --now|--auto|--first\n' "$0" >&2; exit 2 ;;
esac

mkdir -p "${STATE_DIR}"

log() {
    printf '%s %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*" >> "${STATE_DIR}/update.log"
    [[ "${mode}" != auto ]] && printf '%s\n' "$*"
    return 0
}

# For the next interactive shell (see linux/zshrc).
notice() {
    log "$*"
    [[ "${mode}" == auto ]] && printf '[dotfiles] %s\n' "$*" >> "${STATE_DIR}/notice"
    return 0
}

# Only one run at a time, even if many shells start at once.
exec 9> "${STATE_DIR}/update.lock"
flock -n 9 || exit 0

if [[ "${mode}" == auto ]]; then
    boot_id="$(cat /proc/sys/kernel/random/boot_id 2>/dev/null || true)"
    if [[ -n "${boot_id}" && -r "${STATE_DIR}/last-boot" && "$(< "${STATE_DIR}/last-boot")" == "${boot_id}" ]]; then
        exit 0
    fi
    # Remember first: without a network it is not tried again during this boot.
    printf '%s\n' "${boot_id}" > "${STATE_DIR}/last-boot"
fi

if ! command -v git > /dev/null; then
    log 'git not found, no update.'
    exit 0
fi

cd -- "${DOTFILES_DIR}"

#------------------------------------------------------------------------------
# Release checkouts without local changes only
#------------------------------------------------------------------------------
# A release checkout is detached on a tag v*. Whoever works on a branch is
# developing, and nothing is switched there.
current_tag="$(git describe --exact-match --tags --match 'v*' HEAD 2>/dev/null || true)"
if [[ "${mode}" != first ]] && { [[ -z "${current_tag}" ]] || git symbolic-ref -q HEAD >/dev/null; }; then
    log 'Not a release checkout (branch instead of tag v*), no update.'
    exit 0
fi
# First switch from a branch: check out even if the branch already sits exactly on
# the newest tag, otherwise the clone would stay on the branch.
if [[ "${mode}" == first ]] && git symbolic-ref -q HEAD >/dev/null; then
    current_tag=''
fi
if [[ -n "$(git status --porcelain --untracked-files=no)" ]]; then
    notice "Local changes in ${DOTFILES_DIR}, update to a new release skipped."
    exit 0
fi

#------------------------------------------------------------------------------
# Fetch new tags
#------------------------------------------------------------------------------
# Only tags, nothing else; --force in case a tag was moved. Whether it is valid is
# then up to the signature alone.
if ! timeout 60 git -c credential.interactive=never fetch --quiet --force --no-write-fetch-head \
        origin '+refs/tags/v*:refs/tags/v*' 2>>"${STATE_DIR}/update.log"; then
    log 'Fetching the tags failed (offline?).'
    exit 0
fi

latest_tag="$(git tag --list 'v*' --sort=-v:refname | head -n 1)"
if [[ -z "${latest_tag}" ]]; then
    log 'There is no release (tag v*) yet.'
    exit 0
fi
if [[ "${latest_tag}" == "${current_tag}" ]]; then
    log "Up to date: ${current_tag}"
    exit 0
fi

# Forward only: the new release must build on the installed one.
if [[ -n "${current_tag}" ]] && ! git merge-base --is-ancestor HEAD "${latest_tag}^{commit}"; then
    notice "WARNING: ${latest_tag} does not build on ${current_tag}, not installed."
    exit 1
fi

#------------------------------------------------------------------------------
# Verify the signature
#------------------------------------------------------------------------------
if ! command -v gpg > /dev/null; then
    notice 'WARNING: gpg not found, cannot verify releases. Not updated.'
    exit 1
fi

# An empty keyring of its own: only the bundled key counts, not what happens to be
# in the user's keyring.
gnupg_home="$(mktemp -d)"
trap 'rm -rf -- "${gnupg_home}"' EXIT
chmod 700 "${gnupg_home}"
GNUPGHOME="${gnupg_home}" gpg --batch --quiet --import "${DOTFILES_DIR}/keys/dotfiles-signing-key.asc" 2>/dev/null

if ! status="$(GNUPGHOME="${gnupg_home}" git -c gpg.format=openpgp -c gpg.program=gpg \
        verify-tag --raw "${latest_tag}" 2>&1)"; then
    notice "WARNING: the signature of ${latest_tag} is invalid or missing, not installed."
    exit 1
fi

# VALIDSIG <subkey> ... <primary key> (11th field after the prefix)
signer="$(printf '%s\n' "${status}" | awk '$1 == "[GNUPG:]" && $2 == "VALIDSIG" { print $12; exit }')"
if [[ -z "${signer}" ]] || ! grep -qxF -- "${signer}" "${DOTFILES_DIR}/keys/allowed-fingerprints"; then
    notice "WARNING: ${latest_tag} is signed with an unknown key (${signer:-none}), not installed."
    exit 1
fi
if grep -qE '^\[GNUPG:\] (BADSIG|EXPKEYSIG|REVKEYSIG|EXPSIG|ERRSIG)' <<< "${status}"; then
    notice "WARNING: the signature of ${latest_tag} is expired or revoked, not installed."
    exit 1
fi

#------------------------------------------------------------------------------
# Switch and link again
#------------------------------------------------------------------------------
previous="${current_tag:-$(git rev-parse --short HEAD)}"
git -c advice.detachedHead=false checkout --quiet "${latest_tag}"
# From here on the new, verified release is active and may create new links.
"${DOTFILES_DIR}/linux/install.sh" --quiet
# Open shells notice the update themselves (linux/zshrc), and the shell that shows this is new.
notice "Updated: ${previous} -> ${latest_tag} (signed by ${signer})."
