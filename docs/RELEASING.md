# Releases and automatic updates

Kite updates itself with [Sparkle](https://sparkle-project.org). Each GitHub release carries
`Kite-<version>.dmg` (first installs), `Kite-<version>.zip` (updates), small delta updates from
recent releases, and `appcast.xml`, which installed copies check every hour. Every update is signed
with an EdDSA key whose public half is in the app; an update the private half didn't sign is refused.

## Publishing (Kite's Chromium)

Two steps, so the packaged app can be tried before anyone gets it:

```sh
scripts/release.sh 0.4.3 --chromium --package-only   # builds, signs, notarizes; publishes nothing
# install build/release/chromium.noindex/Kite.app and try it, then:
scripts/release.sh 0.4.3 --chromium --publish-only --notes "What's new, shown in the update dialog."
```

`release.sh` refuses to publish when `main` isn't pushed, when the build number (the commit count)
isn't higher than the published one, or when the packaged app is from another commit.
Packaging leaves kite-core's `out/Release` built under the release app id; kite-core's
`run-kite-shell.sh` refuses to start that copy until it's rebuilt.

`scripts/release.sh <version>` without `--chromium` builds and publishes the CEF app;
`.github/workflows/release.yml` can do the same from a pushed `v*` tag.

## One-time setup

On a new signing Mac with `gh` signed in: `scripts/setup-updates.sh`, then commit the public key it
writes. Notarization needs `xcrun notarytool store-credentials kite-notary --apple-id <id> --team-id 4TK5PNR392`.
Back up the Sparkle private key (Keychain item "Private key for signing Sparkle updates", account
`dev.embark.browser`): if it's lost, installed copies can't accept updates.
