# Releases

A [release](https://github.com/MarcJose/shell/releases) is a signed Git tag, such as `v1.0.0`.
There is nothing to build or to download: installations fetch the tag and check it out. Versions
follow [Semantic Versioning](https://semver.org). How a release is made is in
[RELEASING.md](../RELEASING.md).

## Checking a release

The updates check the signature by themselves, see
[architecture.md](architecture.md#how-an-update-decides). By hand, import the key first and compare
its fingerprint with the one in the [README](../README.md#install):

```sh
gpg --import keys/dotfiles-signing-key.asc
gpg --fingerprint 32CA43F6C7476822
git verify-tag v1.0.0
```

`git verify-tag` has to report a good signature. GnuPG also warns that the key is not certified with
a trusted signature: that only means that you have not signed the key yourself.

The archives that GitHub adds to each release have no signature. Use a clone instead.

## A new key

`keys/allowed-fingerprints` lists the keys that may sign. A new key goes into a release that is
still signed with the old one, and signs the releases after that.
