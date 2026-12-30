# shellcheck shell=bash
# Claude Code and the GitHub Copilot CLI
#------------------------------------------------------------------------------
# On Arch from the AUR, so that yay updates them; one that is there already stays.
if [[ "${SETUP_DISTRO}" == arch ]]; then
    have claude || aur_install claude-code
    have copilot || aur_install github-copilot-cli-bin
    return 0
fi

# The installer of Anthropic checks the program by its checksum, puts it into ~/.local/bin and
# leaves the shell files alone. Claude Code updates itself from then on.
if have claude; then
    info "Claude Code $(claude --version 2>/dev/null </dev/null || true)"
elif installer="$(curl -fsSL --retry 3 https://claude.ai/install.sh)" && bash <<< "${installer}" >/dev/null; then
    info 'Claude Code installed.'
else
    warn 'Claude Code: cannot install it, skipped.'
fi
unset installer

copilot_arch=x64
[[ "$(uname -m)" != aarch64 ]] || copilot_arch=arm64
release_binary github/copilot-cli copilot "copilot-linux-${copilot_arch}.tar.gz" "${HOME}/.local/bin"
unset copilot_arch
