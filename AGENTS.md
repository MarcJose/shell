# Instructions for coding agents

shell holds the configuration of zsh and PowerShell, and scripts that set up machines. This page has
only what the documents do not say, or what is easy to miss.

## Read first

| For | Read |
|---|---|
| the checks, commits | [CONTRIBUTING.md](CONTRIBUTING.md) |
| where code belongs, and why | [docs/architecture.md](docs/architecture.md) |
| what the user sees | [docs/usage.md](docs/usage.md) |
| a release | [RELEASING.md](RELEASING.md) |

## Making a change

1. One subject for each pull request, on a branch of its own.
2. A fix needs a test of the behavior that failed. Take the fix out once and see the test fail.
3. Describe what users notice in `CHANGELOG.md`, and changed behavior in `docs/usage.md` as well.
4. Run `tests/check.sh`.
5. Commit with `--signoff`.

## Leave to a person

- Merging, tags, releases and pushing to protected branches.
- Running the setup scripts, `install.sh` or `tests/windows.ps1 -Install` on a real machine. They
  change it; use a virtual machine or the CI.
- Changing anything in `keys/`.

## Easy to miss

- Do not switch off a check or skip a test to make a build pass.
- No secrets, private paths or personal data in commits, issues and pull requests.
- Another `HOME` is not enough to try something: `XDG_CONFIG_HOME`, `GNUPGHOME` and others may still
  lead to the real files. `tests/linux.sh` starts with `env -i`.
- `linux/profile` is read by dash and bash as well, so it has to stay POSIX sh.
- PowerShell files have ASCII characters only and have to work in 5.1.
- Every change to `main` reaches the old installations through `linux/migrate.zsh` and
  `windows/Microsoft.PowerShell_profile.ps1`, without a signature. Change those two with care.
- The header comments of `install.sh`, `update.sh`, `ubuntu.sh` and `arch.sh` are their help text, printed by line
  number. The second line of a module is its description in `--list`.
