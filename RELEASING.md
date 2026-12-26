# Releasing shell

This guide is for the maintainers. What a release is, and how to check it, is in
[docs/releases.md](docs/releases.md). The commands here release version 1.2.0, as an example.

Every installation fetches a new release at its next boot, so try it on a machine first.

## Preparing the release

1. On a branch such as `release/1.2.0`, give the section `Unreleased` of `CHANGELOG.md` the version
   and the date: `## [1.2.0] - 2027-01-31`. This section becomes the text of the release.
2. Run `tests/check.sh`, and `tests/windows.ps1` on Windows or with PowerShell on Linux.
3. Open a pull request with the title `chore(release): 1.2.0` and merge it into `main`.

## Tagging the release

Tag the merge on `main` once its checks pass, and push the tag:

```sh
git switch main && git pull
git tag -s v1.2.0 -m v1.2.0
git verify-tag v1.2.0
git push origin v1.2.0
```

The tag has to be signed with a key from `keys/allowed-fingerprints`, otherwise installations refuse
it. It has to build on the last release as well. The tag starts `.github/workflows/release.yml`, which
publishes the release.

Nobody can move or delete such a tag. If something is wrong, correct it on `main` and release the
next version.
