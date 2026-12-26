# Security

shell runs in every terminal you open, updates itself, and its setup scripts change the system with
admin rights. Reports of flaws are welcome, and each one gets serious attention.

## Reporting a vulnerability

Please report it privately, not in a public issue or pull request:

- through GitHub, under
  [Security → Report a vulnerability](https://github.com/MarcJose/shell/security/advisories/new),
  the preferred way, or
- by mail to Marc Jose, [marc@hahn-jose.de](mailto:marc@hahn-jose.de).

Helpful are the version (`git describe --tags` in the clone), the system, the steps that show the
problem, and what an attacker gains by it. A rough report is better than none.

You can expect an answer within a week. Once the problem is clear, a new release fixes it, and a
GitHub security advisory describes it. Unless you prefer otherwise, the advisory and the changelog
name you. Please keep the details private until the release is out. If a fix takes longer than 90
days, you and the maintainer agree on a date together.

## Supported versions

Fixes go into the newest release only. Installations fetch it by themselves.

## What counts

Among others:

- An update that installs something without a valid signature by an allowed key, or goes back to an
  older version.
- An old installation that runs files of the clone before their signature is checked.
- The name of a branch, a folder or a file that makes the shell run something.
- A setup script that opens a service to the network, or leaves the system weaker than it says.
- A download that is used without the check that [docs/usage.md](docs/usage.md) describes.
- Another user of the same machine who gets their own code to run in your shell.

A flaw in one of the installed programs belongs to its project.

## What to know

- The first installation trusts the clone. Compare the fingerprint with the one in the
  [README](README.md#install).
- The switch of old installations trusts `main` once, as those always did. From then on, only
  signed releases count.
- shell sends no data about you. It contacts GitHub for updates, and the setup scripts contact the
  sources of the packages. Some functions ask other services, only when you call them.
