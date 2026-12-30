# Contributing to shell

Thank you for helping. Bug reports, ideas and code are all welcome. Everyone taking part follows
the [Code of Conduct](CODE_OF_CONDUCT.md). Security problems go through [SECURITY.md](SECURITY.md),
not public issues.

## Issues

Bugs and ideas go into the [issues](https://github.com/MarcJose/shell/issues/new/choose), each with
its form. For a larger change, open an Idea first, so that you can agree on the way before you spend
time on it.

## The checks

```sh
tests/check.sh             # everything below
tests/check.sh --lint      # syntax and ShellCheck
tests/check.sh --texts     # license headers and prose
tests/check.sh --tests     # installation, updates and the switch of old installations
```

They need `git`, `gpg`, `jq`, `reuse`, `script`, `shellcheck`, `vale` and `zsh`. The tests run in an empty
home folder with a key of their own, and never touch your files.

The PowerShell scripts have their own checks, which need the module PSScriptAnalyzer and also run in
PowerShell on Linux:

```powershell
./tests/windows.ps1
```

With `-Install`, it also tests the updates and the profile. That changes your own profile, so use it
in a virtual machine only. `tools/new-windows-test-vm.ps1` creates one with Hyper-V, from an elevated
PowerShell and an ISO file of Windows 11. Take a checkpoint after the installation, to go back to
before each run:

```powershell
.\tools\new-windows-test-vm.ps1 -IsoPath C:\path\to\Win11.iso
```

The CI runs all of them for every pull request. Nothing tests the setup of whole machines
automatically: try a change to it in a virtual machine.

## Making a change

- **Tests.** New behavior of the installation or the updates gets a test in `tests/`.
- **Code.** Code, comments and commit messages are in English. Comments say why, not what. Vale
  checks the documentation against the Google developer documentation style, with the exceptions in
  `.vale.ini`. Words that it does not know go into
  `.vale/styles/config/vocabularies/Shell/accept.txt`.
- **Layout.** [docs/architecture.md](docs/architecture.md) describes the files and how they work
  together.
- **Running again.** Every step of a setup can run again, and changes only what is not right yet.

## Branches

This repository uses GitHub flow. Branch off `main` and open the pull request against it.
It is merged with a merge commit, so each of your commits ends up in `main` as it is.

Start the name of the branch with `feature/`, `fix/`, `hotfix/`, `perf/`, `refactor/`, `docs/`,
`test/`, `build/`, `ci/` or `chore/`, in lower case, such as `fix/short-name`.

## Commits and pull requests

Commit messages follow [Conventional Commits](https://www.conventionalcommits.org):

```
type(scope): what the change does, in the present tense

Why it is needed, and what a reviewer should know.
```

The types are `feat`, `fix`, `perf`, `refactor`, `docs`, `test`, `build`, `ci`, `chore`, `style`
and `revert`. The scope is optional. A `!` after the type or scope marks a breaking change. The
title of a pull request follows the same form.

Sign off every commit with `git commit -s`, which certifies the
[Developer Certificate of Origin](https://developercertificate.org). A workflow checks the title, the
branch and the commits.

Sign your commits with your key as well: a pull request with unsigned commits cannot be merged.
GitHub explains [how to sign](https://docs.github.com/en/authentication/managing-commit-signature-verification/signing-commits).

Describe a change that users notice in `CHANGELOG.md`, under `Unreleased`.

[RELEASING.md](RELEASING.md) describes how the maintainers make a release.

## License

shell is under the [MIT license](LICENSE). By contributing, you agree to publish your contribution
under it.
