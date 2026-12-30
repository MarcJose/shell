# shellcheck shell=bash
# Browsers from the package sources of their vendors
#------------------------------------------------------------------------------
# Chromium is only a snap on Ubuntu, and Ollama a download of 1.7 GB without updates; both are
# only on Arch.
apt_repo mozilla \
    https://packages.mozilla.org/apt/repo-signing-key.gpg \
    https://packages.mozilla.org/apt mozilla main
# Otherwise apt prefers the package of Ubuntu, which only installs the snap.
printf 'Package: firefox*\nPin: origin packages.mozilla.org\nPin-Priority: 1000\n' \
    | write_file /etc/apt/preferences.d/mozilla
apps=(firefox)
if [[ "$(dpkg --print-architecture)" == amd64 ]]; then
    # The package replaces this source with its own, in the same file.
    if ! dpkg -s google-chrome-stable >/dev/null 2>&1; then
        apt_repo google-chrome \
            https://dl.google.com/linux/linux_signing_key.pub \
            https://dl.google.com/linux/chrome/deb stable main
    fi
    apps+=(google-chrome-stable)
fi
apt_get update || warn 'Not all package sources could be read.'
apt_install_vendor "${apps[@]}"
unset apps
