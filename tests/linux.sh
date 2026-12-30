#!/usr/bin/env bash
# Tests install.sh, update.sh and migrate.zsh in an empty home folder, with a signing key made for
# the test and a local repository in place of GitHub. Needs git, gpg, jq, zsh and script (util-linux).
#
#   tests/linux.sh
set -euo pipefail

root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"

# Start again without the environment of the caller and the Git configuration of the system:
# XDG_*, GNUPGHOME or a rewritten URL could otherwise lead to the real files, keys and repositories.
if [[ -z "${DOTFILES_TEST_DIR:-}" ]]; then
    work="$(mktemp -d)"
    trap 'rm -rf -- "${work}"' EXIT
    mkdir "${work}/home"
    env -i PATH="${PATH}" GIT_CONFIG_NOSYSTEM=1 TERM=xterm-256color LANG=C.UTF-8 HOME="${work}/home" SHELL=/bin/zsh \
        DOTFILES_TEST_DIR="${work}" bash "${BASH_SOURCE[0]}"
    exit
fi
work="${DOTFILES_TEST_DIR}"

failures=0
ok()   { printf 'ok    %s\n' "$1"; }
fail() { printf 'FAIL  %s\n' "$1"; failures=$((failures + 1)); }
# check <what> <command>...
check() {
    local what="$1"
    shift
    if "$@" > /dev/null 2>&1; then
        ok "${what}"
    else
        fail "${what}"
        # What the last terminal and the log of the switch said.
        tail -n 5 "${work}/terminal.out" "${HOME}/.local/state/dotfiles/migrate.log" 2> /dev/null | sed 's/^/      /' || true
    fi
}
not() { ! "$@"; }

#------------------------------------------------------------------------------
# A repository with the files of this checkout and a key of its own
#------------------------------------------------------------------------------
export GNUPGHOME="${work}/gnupg"
mkdir -m 0700 "${GNUPGHOME}"
new_key() {
    gpg --batch --quiet --passphrase '' "${@:2}" --quick-generate-key "$1 <$1@example.invalid>" ed25519 sign never 2>/dev/null
    gpg --list-keys --with-colons "$1@example.invalid" | awk -F: '$1 == "fpr" { print $10; exit }'
}
key="$(new_key good)"
foreign="$(new_key foreign)"

git config --global user.name Test
git config --global user.email test@example.invalid
git config --global init.defaultBranch main
git config --global gpg.program gpg
git config --global advice.detachedHead false
git config --global safe.directory '*'
git config --global url."${work}/origin".insteadOf https://github.com/MarcJose/shell.git

source="${work}/source"
git init -q "${source}"
(cd "${root}" && git ls-files -z --cached --others --exclude-standard | tar --null -T - -cf -) | tar -C "${source}" -xf -
# The foreign key comes along but is not allowed, so that only the list can refuse it.
gpg --armor --export "${key}" "${foreign}" > "${source}/keys/dotfiles-signing-key.asc"
printf '%s\n' "${key}" > "${source}/keys/allowed-fingerprints"
git -C "${source}" add -A
git -C "${source}" commit -qm 'first'

release() { git -C "${source}" tag -s -u "${2:-${key}}" -m "$1" "$1"; }
next_commit() { git -C "${source}" commit -q --allow-empty -m "$1"; }
publish() { rm -rf "${work}/origin"; git clone -q --mirror "${source}" "${work}/origin"; }
drop_tag() { git -C "${source}" tag -d "$1" > /dev/null; }

data="${HOME}/.local/share/dotfiles"
state="${HOME}/.local/state/dotfiles"
# Empties the home folder but for the Git configuration.
new_home() {
    find "${HOME}" -mindepth 1 -maxdepth 1 ! -name .gitconfig -exec rm -rf -- {} +
    printf 'export TEST_OLD_PROFILE=1\n' > "${HOME}/.profile"
    # Without the update in the background, which would go on writing to the clone while the next
    # test deletes it.
    printf 'export TEST_LOCAL=1\nDOTFILES_AUTO_UPDATE=0\n' > "${HOME}/.zshrc.local"
}
at_release() { [[ "$(git -C "${data}" describe --exact-match --tags HEAD 2>/dev/null)" == "$1" ]] && not git -C "${data}" symbolic-ref -q HEAD; }
linked() { [[ "$(readlink -f "${HOME}/.zshrc")" == "${data}/linux/zshrc" ]]; }

#------------------------------------------------------------------------------
echo '== install.sh and update.sh'
#------------------------------------------------------------------------------
release v0.1.0
publish
new_home
printf 'old\n' > "${HOME}/.zshrc"
git clone -q "${work}/origin" "${data}"
check 'install.sh --release runs' "${data}/linux/install.sh" --release
check 'it switches to the signed release' at_release v0.1.0
check 'it links ~/.zshrc' linked
check 'it backs up the old ~/.zshrc' grep -rqx old "${state}/backup"
backups="$(find "${state}/backup" -type f | wc -l)"
check 'a second run succeeds' "${data}/linux/install.sh"
check 'a second run changes nothing' test "$(find "${state}/backup" -type f | wc -l)" = "${backups}"

# Every program but one, to see what happens without it.
without() {
    programs="$(mktemp -d -p "${work}")"
    find /usr/bin/ -maxdepth 1 ! -type d ! -name "$1" -exec ln -s -t "${programs}" {} +
}
for program in git gpg zsh; do
    new_home
    git clone -q "${work}/origin" "${data}"
    without "${program}"
    PATH="${programs}" "${data}/linux/install.sh" --release > "${work}/install.out" 2>&1 && status=0 || status=$?
    check "without ${program}, install.sh --release says so" grep -q "missing: ${program/gpg/gnupg}" "${work}/install.out"
    check 'and changes nothing' test "${status} $(cat "${HOME}/.profile") $(ls -A "${HOME}/.local")" = '1 export TEST_OLD_PROFILE=1 share'
done

# The end of linux/setup/ubuntu.sh, which cannot run here as a whole.
setup_release() {
    # shellcheck disable=SC2016
    DOTFILES_DIR="${data}" bash -Eeuo pipefail -c '
        trap "echo ERR; exit 9" ERR
        ASSUME_YES=true WARNINGS=()
        . "${DOTFILES_DIR}/linux/setup/lib.sh"
        use_release' > "${work}/setup.out" 2>&1
}
on_main() { [[ "$(git -C "${data}" symbolic-ref --short HEAD)" == main ]]; }
new_home
git clone -q "${work}/origin" "${data}"
echo change >> "${data}/README.md"
check 'the setup leaves a clone with changes alone' setup_release
check 'and it stays on main' on_main
git -C "${data}" commit -qam 'own commit'
check 'the setup leaves a clone with own commits alone' setup_release
check 'and it stays on main' on_main
git -C "${data}" reset -q --hard origin/main
check 'the setup switches a fresh clone' setup_release
check 'to the signed release' at_release v0.1.0
check 'a second run of the setup succeeds' setup_release

update() { "${data}/linux/update.sh" --now > "${work}/update.out" 2>&1 || true; }
# refused <reason>: still at v0.2.0, with this message
refused() { at_release v0.2.0 && grep -q "$1" "${work}/update.out"; }

next_commit second
release v0.2.0
publish
update
check 'a new signed release is installed' at_release v0.2.0

# An open terminal while the version changes, with three prompts after the change.
open_terminal() {
    printf '%s\n' true "git -C '${data}' checkout -q $1" true true true exit | zsh -i > "${work}/terminal.out" 2>&1 || true
    git -C "${data}" checkout -q v0.2.0
}
hints() { test "$(grep -c 'is installed. Run "exec zsh"' "${work}/terminal.out")" = "$1"; }
open_terminal v0.1.0
check 'an open terminal says once that another version is installed' hints 1
check 'and which one' grep -qF '[dotfiles] v0.1.0 is installed' "${work}/terminal.out"
open_terminal v0.2.0
check 'and nothing without a change' hints 0

next_commit third
git -C "${source}" tag -a -m v0.3.0 v0.3.0
publish
update
check 'an unsigned release is refused' refused 'invalid or missing'
drop_tag v0.3.0

release v0.3.0 "${foreign}"
publish
update
check 'a release signed by another key is refused' refused 'unknown key'
drop_tag v0.3.0

release v0.3.0
publish
without gpg
PATH="${programs}" "${data}/linux/update.sh" --now > "${work}/update.out" 2>&1 || true
check 'without gpg, no release is installed' refused 'gpg not found'
drop_tag v0.3.0

# Signed for a single second.
printf '#!/bin/sh\nexec gpg --default-sig-expire seconds=1 "$@"\n' > "${work}/gpg-short"
chmod +x "${work}/gpg-short"
git -C "${source}" -c gpg.program="${work}/gpg-short" tag -s -u "${key}" -m v0.3.0 v0.3.0
sleep 2
publish
update
check 'an expired signature is refused' refused 'invalid or missing\|expired'
drop_tag v0.3.0

git -C "${source}" checkout -q --orphan other
git -C "${source}" commit -qm 'other history'
release v0.3.0
publish
update
check 'a release of another history is refused' refused 'does not build on'
drop_tag v0.3.0
git -C "${source}" checkout -q main

release v0.3.0
publish
echo change >> "${data}/README.md"
update
check 'local changes prevent the update' refused 'Local changes'
git -C "${data}" checkout -q README.md
update
check 'without them, the update goes on' at_release v0.3.0

#------------------------------------------------------------------------------
echo '== Setup of a machine'
#------------------------------------------------------------------------------
# Every module needs a file, and its second line is the description.
for distribution in ubuntu arch; do
    "${root}/linux/setup/${distribution}.sh" --list > "${work}/list.out" 2>&1 && status=0 || status=$?
    check "${distribution}.sh finds all modules" test "${status}" = 0
    check 'and each has a description' not grep -qE '^[^ ]+ *$|No such file' "${work}/list.out"
done

# In a terminal that has loaded the profile before the folder was there.
new_home
# shellcheck disable=SC2016
check 'the setup finds programs in ~/.local/bin' bash -c '
    . "$1/linux/profile"
    set -- "$1" --list
    SETUP_DIR="$1/linux/setup" DOTFILES_DIR="$1" SETUP_DISTRO=arch MODULES=()
    trap "[[ :\${PATH}: == *:\${HOME}/.local/bin:* ]] || kill -TERM \$\$" EXIT
    shift
    . "${SETUP_DIR}/run.sh"' - "${root}"

# setup_lib <commands>: runs them like a module, with fakes of apt. One package cannot be downloaded.
mkdir -p "${work}/setup-bin"
printf '#!/bin/sh\nexec env "$@"\n' > "${work}/setup-bin/sudo"
printf '#!/bin/sh\nprintf "good\\nbroken\\nlast\\n"\n' > "${work}/setup-bin/apt-cache"
printf '#!/bin/sh\ncase "$*" in *broken*) exit 100 ;; esac\necho "$*" >> "%s"\n' "${work}/apt.log" > "${work}/setup-bin/apt-get"
printf '#!/bin/sh\nexit 6\n' > "${work}/setup-bin/curl"
printf '#!/bin/sh\necho amd64\n' > "${work}/setup-bin/dpkg"
chmod +x "${work}"/setup-bin/*
setup_lib() {
    : > "${work}/apt.log"
    PATH="${work}/setup-bin:${PATH}" SETUP_FILES="${root}/linux/setup/files" HOME="${work}" bash -Eeuo pipefail -c '
        shopt -s lastpipe
        ASSUME_YES=true FILE_CHANGED=false WARNINGS=()
        . "$1/linux/setup/lib.sh"
        eval "$2"' - "${root}" "$1" > "${work}/setup.out" 2>&1
}
check 'a vendor package that fails does not stop the setup' setup_lib 'apt_install_vendor good broken last'
check 'it is reported' grep -q 'Not installed: broken' "${work}/setup.out"
check 'and the others are installed' test "$(grep -cE ' install (good|last)$' "${work}/apt.log")" = 2
check 'a source without its key does not stop the setup' setup_lib 'apt_repo test https://example.org/key https://example.org stable'
# add_repo <key>: apt_repo without root, with this file as the key.
printf '\231\001binary' > "${work}/binary.key"
printf -- '-----BEGIN PGP PUBLIC KEY BLOCK-----\n' > "${work}/text.key"
add_repo() {
    setup_lib "curl() { cp '${work}/$1' \"\${@: -1}\"; }; sudo() { :; }; write_file() { cat > \"\$HOME/test.sources\"; }
        apt_repo test https://example.org/key https://example.org stable"
}
check 'a binary key of a source is a .gpg file' add_repo binary.key
check 'as apt wants it' grep -q '^Signed-By: .*/test\.gpg$' "${work}/test.sources"
check 'a key in text is an .asc file' add_repo text.key
check 'as apt wants it, too' grep -q '^Signed-By: .*/test\.asc$' "${work}/test.sources"
check 'a failed download can be handled' setup_lib 'if download_verified https://example.org/file "$HOME/file" 0; then exit 1; fi'

# A release on GitHub, whose file has another checksum the second time.
mkdir -p "${work}/release"
printf '#!/bin/sh\necho tool 1.2.3\n' > "${work}/release/tool"
chmod +x "${work}/release/tool"
tar -C "${work}/release" -czf "${work}/release/tool_1.2.3.tar.gz" tool
cat > "${work}/setup-bin/curl" <<EOF
#!/bin/sh
for last; do :; done
case "\$*" in
    *-*L*releases/latest*) printf 'HTTP/2 301\\r\\nlocation: https://github.com/new/tool/releases/latest\\r\\nHTTP/2 302\\r\\nlocation: https://github.com/new/tool/releases/tag/v1.2.3\\r\\n' ;;
    *releases/latest*) printf 'HTTP/2 301\\r\\nlocation: https://github.com/new/tool/releases/latest\\r\\n' ;;
    *api.github.com*)
        echo '{'
        echo '  "tag_name": "v1.2.3",'
        echo '  "assets": [{ "name": "tool_1.2.3.tar.gz", "digest": "sha256:'"\$(cat "${work}/release/sum")"'" },'
        echo '    { "name": "plain", "digest": "sha256:'"\$(sha256sum "${work}/release/tool" | cut -d' ' -f1)"'" }]'
        echo '}' ;;
    */plain*) cp "${work}/release/tool" "\${last}" ;;
    *) cp "${work}/release/tool_1.2.3.tar.gz" "\${last}" ;;
esac
EOF
install_tool() { setup_lib 'release_binary owner/tool tool "tool_@V@.tar.gz" "$HOME/tools"'; }
echo 0000 > "${work}/release/sum"
check 'a program with a wrong checksum stops the setup' not install_tool
check 'and is not installed' test ! -e "${work}/tools/tool"
sha256sum "${work}/release/tool_1.2.3.tar.gz" | cut -d' ' -f1 > "${work}/release/sum"
check 'with the right one, it is installed' install_tool
check 'and works' test "$("${work}/tools/tool")" = 'tool 1.2.3'
check 'it is not downloaded again' setup_lib 'github_download() { exit 1; }; release_binary owner/tool tool "tool_@V@.tar.gz" "$HOME/tools"'
check 'a program that is no archive is installed as well' setup_lib 'release_binary owner/tool plain plain "$HOME/tools"'
check 'and works, too' test "$("${work}/tools/plain")" = 'tool 1.2.3'

# good is there already, from a package with another name.
cat > "${work}/setup-bin/pacman" <<'EOF'
#!/bin/sh
case "$1" in
    -Slq) printf 'good\nnew\n' ;;
    -T) shift; for p; do [ "$p" = good ] || { echo "$p"; missing=1; }; done; [ -z "$missing" ] || exit 127 ;;
    -Q) exit 1 ;;
    *) echo "$*" >> "$HOME/pacman.log" ;;
esac
EOF
printf '#!/bin/sh\necho "$*" >> "$HOME/yay.log"\n' > "${work}/setup-bin/yay"
chmod +x "${work}/setup-bin/pacman" "${work}/setup-bin/yay"
check 'packages of Arch are installed' setup_lib 'pacman_install_available good new; pacman_install_available good; aur_install good-bin new-bin'
check 'but not what another package has already' test "$(cat "${work}/pacman.log")" = '-S --needed --noconfirm new'
check 'nor from the AUR' not grep -q good "${work}/yay.log"
rm "${work}/setup-bin/pacman" "${work}/setup-bin/yay"

# ssh here knows only some of the algorithms.
printf '#!/bin/sh\ncase "$2" in kex) echo new-kex ;; key) echo ssh-ed25519 ;; cipher) echo aes ;; esac\n' > "${work}/setup-bin/ssh"
chmod +x "${work}/setup-bin/ssh"
check 'algorithms that ssh does not know are left out' setup_lib 'printf "Port 22\n  KexAlgorithms   newer,new-kex\nHostKeyAlgorithms ssh-new,ssh-ed25519,rsa\n" | ssh_known_algorithms > "$HOME/ssh.out"'
check 'and the rest stays' test "$(cat "${work}/ssh.out")" = "$(printf 'Port 22\n  KexAlgorithms   new-kex\nHostKeyAlgorithms ssh-ed25519')"
rm "${work}/setup-bin/ssh"
check 'ssh accepts its configuration' setup_lib 'ssh_known_algorithms < "${SETUP_FILES}/ssh/config" > "$HOME/ssh.conf"; ssh -F "$HOME/ssh.conf" -G github.com'
check 'with the key for GitHub' grep -q '^identityfile ~/.ssh/id_ecdsa_521$' "${work}/setup.out"

printf ';extension=bz2\nextension=curl\nextension = "gd.so" ; pictures\n extension=/usr/lib/php/modules/intl.so\n' > "${work}/php.ini"
check 'PHP extensions that are on already are left out' setup_lib 'printf "; list\nextension = bz2\nextension = gd\nextension = intl\nextension = xsl\n" | php_missing_extensions "$HOME/php.ini" > "$HOME/php.out"'
check 'and the others stay' test "$(cat "${work}/php.out")" = "$(printf '; list\nextension = bz2\nextension = xsl')"

conf="${work}/updatedb.conf"
check 'plocate gets a configuration before it is installed' setup_lib 'exclude_windows_drives "$HOME/updatedb.conf"'
check 'that leaves out the drives of Windows' grep -q '^PRUNEFS="9p ' "${conf}"
printf 'PRUNEPATHS="/mine"\nPRUNEFS = "nfs tmpfs"\n' > "${conf}"
setup_lib 'exclude_windows_drives "$HOME/updatedb.conf"; exclude_windows_drives "$HOME/updatedb.conf"'
check 'an existing one keeps its other settings' test "$(cat "${conf}")" = "$(printf 'PRUNEPATHS="/mine"\nPRUNEFS = "9p nfs tmpfs"')"

#------------------------------------------------------------------------------
echo '== Welcome message'
#------------------------------------------------------------------------------
fake="$(mktemp -d -p "${work}")"
cat > "${fake}/lspci" <<'EOF'
#!/bin/sh
echo '00:1f.3 Audio device: Intel Corporation Cannon Lake PCH cAVS (rev 10)'
echo '03:00.0 VGA compatible controller: Advanced Micro Devices, Inc. [AMD/ATI] Navi 23 [Radeon RX 6600/6600 XT/6600M] (rev c7)'
echo '04:00.0 3D controller: NVIDIA Corporation GA104 [GeForce RTX 3070] (rev a1)'
echo '05:00.0 Display controller: Intel Corporation UHD Graphics 620 (rev 07)'
EOF
chmod +x "${fake}/lspci"
welcome() {
    # shellcheck disable=SC2016
    PATH="${fake}:${PATH}" zsh -fc 'COLUMNS=$1; . "$2/linux/shell/40-system.sh"; __welcome' - "$1" "${root}" \
        > "${work}/welcome.out"
}
widest() { awk '{ if (length($0) > max) max = length($0) } END { print max }' "${work}/welcome.out"; }
welcome 100
for name in 'AMD Radeon RX 6600/6600 XT/6600M' 'NVIDIA GeForce RTX 3070' 'Intel UHD Graphics 620'; do
    check "it names the ${name}" grep -qE "^.{2,}${name} *\)?\$" "${work}/welcome.out"
done
check 'it fits into a wide terminal' test "$(widest)" -le 100
welcome 40
check 'and into a narrow one' test "$(widest)" -le 40

#------------------------------------------------------------------------------
echo '== ~/.profile.local'
#------------------------------------------------------------------------------
# A terminal of a desktop session: ~/.profile was read at the login, before the change of the file.
mkdir "${work}/local"
for file in profile zshenv zshrc; do ln -s "${root}/linux/${file}" "${work}/local/.${file}"; done
printf 'DOTFILES_AUTO_UPDATE=0 DOTFILES_WELCOME=0\n' > "${work}/local/.zshrc.local"
# shellcheck disable=SC2016
printf 'export TEST_VALUE=new\nalias test-alias=true\ntest_function() { true; }\nPATH="/test-path:$PATH"\n' > "${work}/local/.profile.local"
# shellcheck disable=SC2120  # check passes the argument.
terminal() { HOME="${work}/local" DOTFILES_PROFILE_LOADED=1 TEST_VALUE=old PATH="/test-path:${PATH}" zsh -ic "$1"; }
check 'a new terminal has its aliases' terminal 'alias test-alias'
check 'and its functions' terminal 'whence test_function'
# shellcheck disable=SC2016
check 'and its changed variables' terminal '[[ $TEST_VALUE == new ]]'
# shellcheck disable=SC2016
check 'and each directory in PATH only once' terminal '[[ ${#${(M)path:#/test-path}} == 1 ]]'

# last_folder <commands>: the folder in which a new shell starts after these commands.
last_folder() {
    mkdir -p "${work}/local/.cache/zsh" "${work}/visited" "${work}/internal"
    rm -f "${work}/local/.cache/zsh/dirs"
    HOME="${work}/local" ZDOTDIR="${work}/local" XDG_CACHE_HOME="${work}/local/.cache" zsh -ic "$1" >/dev/null 2>&1 </dev/null
    head -n 1 "${work}/local/.cache/zsh/dirs" 2>/dev/null
}
check 'a new shell starts in the last folder' test "$(last_folder "cd '${work}/visited'")" = "${work}/visited"
check 'a cd in a subshell does not count' \
    test "$(last_folder "cd '${work}/visited'; x=\$(cd '${work}/internal' && pwd)")" = "${work}/visited"

#------------------------------------------------------------------------------
echo '== WSL'
#------------------------------------------------------------------------------
# Copies that look for the mark of Arch in the test folder, to try both distributions on any system.
mkdir -p "${work}/wsl/linux/os"
for file in "${root}"/linux/os/*.sh; do
    sed "s|/etc/arch-release|${work}/arch-release|g" "${file}" > "${work}/wsl/linux/os/${file##*/}"
done
wsl_update() {
    # shellcheck disable=SC2016
    zsh -fc 'DOTFILES_DIR=$1; . "$1/linux/os/wsl.sh"; alias update' - "${work}/wsl" | grep "sudo $1 "
}
check 'on Ubuntu in WSL, update calls apt' wsl_update apt
touch "${work}/arch-release"
check 'on Arch in WSL, update calls pacman' wsl_update pacman

# OpenSSH of Windows and Linux as fakes; ss names the sockets that listen.
mkdir -p "${work}/wsl-bin" "${work}/windows/Program Files/OpenSSH"
for file in "${work}"/wsl-bin/{ssh,scp,sftp} "${work}/windows/Program Files/OpenSSH"/{ssh,scp,sftp,ssh-add}.exe; do
    printf '#!/bin/sh\n' > "${file}"
done
# wslpath 'C:\' names the drive, and wslpath -u the profile of the user.
printf '#!/bin/sh\n[ "$1" = -u ] && echo "%s/Users/me" || echo "%s"\n' "${work}/windows" "${work}/windows" > "${work}/wsl-bin/wslpath"
printf '#!/bin/sh\nprintf "u_str LISTEN 0 4096 %%s 1 * 0\\n" "%s" "%s"\n' "${work}/listening.sock" "${work}/other.sock" > "${work}/wsl-bin/ss"
printf '#!/bin/sh\n' > "${work}/wsl-bin/socat"
# As after the setup of Ubuntu, the PATH does not lead to the programs of Windows.
printf '#!/bin/sh\nexit 1\n' > "${work}/wsl-bin/cmd.exe"
relay="${work}/windows/Users/me/AppData/Local/Microsoft/WinGet/Packages/albertony.npiperelay_test"
mkdir -p "${work}/windows/Windows/System32" "${relay}"
printf '#!/bin/sh\necho "C:\\\\Users\\\\me"\n' > "${work}/windows/Windows/System32/cmd.exe"
printf '#!/bin/sh\n' > "${relay}/npiperelay.exe"
chmod +x "${work}"/wsl-bin/* "${work}/windows/Program Files/OpenSSH"/* "${work}/windows/Windows/System32/cmd.exe" "${relay}/npiperelay.exe"
# shellcheck disable=SC2016
zsh -fc 'zmodload zsh/net/socket; zsocket -l "$1"' - "${work}/listening.sock"
# wsl_alias <socket> <program>: whether the program is an alias for the one of Windows. With
# WSL_INTEROP, programs of Windows can start.
wsl_alias() {
    # shellcheck disable=SC2016
    SSH_AUTH_SOCK="${work}/$1" PATH="${work}/wsl-bin:${PATH}" \
        zsh -fc 'DOTFILES_DIR=$1; . "$1/linux/os/wsl.sh"; alias "$2"' - "${work}/wsl" "$2" | grep -F "$2.exe"
}
for program in ssh scp sftp; do
    check "in WSL, ${program} is that of Linux with an agent socket" not wsl_alias listening.sock "${program}"
    check "and that of Windows without one" wsl_alias missing.sock "${program}"
done
check 'ssh-add stays that of Windows' wsl_alias listening.sock ssh-add
check 'the socket of another distribution does not count' wsl_alias other.sock ssh
check 'npiperelay of the Windows user is found without the PATH of Windows' not env WSL_INTEROP=/run/WSL/1_interop \
    bash -c "work='${work}'; $(declare -f wsl_alias); wsl_alias missing.sock ssh"
check 'no relay starts where programs of Windows cannot' wsl_alias missing.sock ssh

#------------------------------------------------------------------------------
echo '== Updates on Arch'
#------------------------------------------------------------------------------
# upgrade <program>...: runs the alias with fakes of only these programs, which note their calls.
upgrade() {
    local program tools
    tools="$(mktemp -d -p "${work}")"
    : > "${work}/calls"
    for program in pacman curl nproc "$@"; do
        printf '#!/bin/sh\necho "%s $1" >> "%s"\n' "${program}" "${work}/calls" > "${tools}/${program}"
    done
    [[ ! -e "${tools}/yay" ]] || printf '#!/bin/sh\necho "yay $*" >> "%s"\n' "${work}/calls" > "${tools}/yay"
    printf '#!/bin/sh\nexec "$@"\n' > "${tools}/sudo"
    chmod +x "${tools}"/*
    # shellcheck disable=SC2016
    PATH="${tools}" "$(command -v zsh)" -fc '. "$1/linux/os/arch.sh"; eval upgrade' - "${root}"
}
called() { [[ "$(grep -vE '^(curl|nproc) |-Qdtq' "${work}/calls" | paste -sd ' ')" == "$1" ]]; }
check 'upgrade works without the optional programs' upgrade
check 'and updates the packages' called 'pacman -Syu pacman -Rns'
check 'upgrade works with all of them' upgrade yay updatedb pkgfile reflector paccache
check 'and calls each one' called 'reflector --latest pacman -Syu yay -Sua --devel updatedb  pkgfile --update paccache -rk pacman -Rns'

#------------------------------------------------------------------------------
echo '== migrate.zsh'
#------------------------------------------------------------------------------
for os in archlinux ubuntu wsl-ubuntu; do
    check "${os}/.zshrc leads to migrate.zsh" cmp "${root}/${os}/.zshrc" "${root}/linux/migrate.zsh"
done

# Opens a terminal, types a command that prints a line, waits for the line and closes the terminal.
# A slow computer only takes longer: whatever runs before the prompt is not cut off.
terminal() {
    : > "${work}/terminal.out"
    # Reading the output while it is written is the point.
    # shellcheck disable=SC2094
    {
        # The shell in the terminal expands it.
        # shellcheck disable=SC2016
        echo 'echo "RESULT local=$TEST_LOCAL old=$TEST_OLD_PROFILE"'
        for _ in {1..300}; do
            # The typed command shows up as well, with the $ in it.
            grep -q 'RESULT local=[^$]' "${work}/terminal.out" && break
            sleep 0.2
        done
        echo exit
    } | timeout 90 script -qefc 'zsh -i' /dev/null > "${work}/terminal.out" 2>&1 || true
}
bridge() { cp "${root}/linux/migrate.zsh" "${HOME}/.zshrc"; }
usable() { grep -q 'RESULT local=1' "${work}/terminal.out"; }
unchanged() { [[ ! -L "${HOME}/.zshrc" && ! -e "${data}" && ! -e "${data}.new" && ! -e "${state}/migration-unverified" ]]; }

new_home
bridge
terminal
check 'an old installation switches to the release' at_release v0.3.0
check 'it is linked' linked
check 'the new shell loads the local file' usable
check 'nothing marks the clone as unverified' test ! -e "${state}/migration-unverified"

new_home
bridge
check 'a single command stays silent' test "$(zsh -ic 'echo only this' 2>/dev/null)" = 'only this'
check 'and changes nothing' unchanged

git -C "${source}" tag -l | xargs git -C "${source}" tag -d > /dev/null
publish
terminal
check 'without a release, nothing changes' unchanged
check 'and the shell is usable' usable

git -C "${source}" tag -a -m v0.1.0 v0.1.0
publish
terminal
check 'with an unsigned release, nothing changes' unchanged
drop_tag v0.1.0

mv "${work}/origin" "${work}/away"
terminal
check 'offline, nothing changes' unchanged
check 'and the shell is usable' usable
rm -rf "${work}/away"

# What is left of an unverified clone must never run.
publish
mkdir -p "${data}/linux" "${state}"
printf '#!/bin/sh\ntouch "%s/executed"\n' "${work}" > "${data}/linux/install.sh"
chmod +x "${data}/linux/install.sh"
touch "${state}/migration-unverified"
terminal
check 'the rest of an unverified clone does not run' test ! -e "${work}/executed"
check 'and is deleted' unchanged

new_home
mkdir -p "${data%/*}"
git clone -q "${work}/origin" "${data}"
echo change >> "${data}/README.md"
bridge
terminal
check "the user's own clone is linked" linked
check 'and stays on its branch, with its changes' test "$(git -C "${data}" symbolic-ref --short HEAD) $(git -C "${data}" status --short)" = 'main  M README.md'

gpgconf --kill all 2>/dev/null || true
if ((failures > 0)); then
    printf '%s of the tests failed.\n' "${failures}"
    exit 1
fi
echo 'All tests passed.'
