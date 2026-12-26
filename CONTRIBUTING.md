# Contributing to shell

Thank you for helping. Bug reports, ideas and code are all welcome. Everyone taking part follows
the [Code of Conduct](CODE_OF_CONDUCT.md). Security problems go through [SECURITY.md](SECURITY.md),
not public issues.

## Issues

Bugs and ideas go into the [issues](https://github.com/MarcJose/shell/issues/new/choose), each with
its form. For a larger change, open an Idea first, so that you can agree on the way before you spend
time on it.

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

## Releases

1. On a branch such as `release/1.2.0`, give the section `Unreleased` of `CHANGELOG.md` the version
   and the date: `## [1.2.0] - 2027-01-31`. Merge it into `main`.
2. Tag the merge on `main` and push the tag: `git tag -s v1.2.0 -m v1.2.0 && git push origin v1.2.0`

The tag must be signed (`-s`) with a key from `keys/allowed-fingerprints`, otherwise installations
refuse the update. The tag starts the workflow that publishes the release. Such tags cannot be moved or deleted.
