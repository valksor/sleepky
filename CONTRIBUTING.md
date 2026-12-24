# Contributing

Branch from `master`, keep each pull request to one change, add a [changelog fragment](#changelog), and make sure that `make test`, `make build` and `make changelog` pass. By contributing you agree that your contribution is licensed under the [BSD-3-Clause license](LICENSE).

## Changelog

Each change adds one small file, `changelog/YYYY-MM-DD-<slug>.md`, also when it changes only the documentation. [changelog/README.md](changelog/README.md) has the format. CI fails without it, and then nothing is released. Add the fragment in a new commit and push again. Commits by Dependabot need none.

`make changelog` runs the same check. Run it after you commit and before you push. It needs the Node version in `.nvmrc`.

The release notes and `CHANGELOG.md` are public. They credit an outside contributor by GitHub login, or else by the author name of the commit. They never show the email address.

## Releases

Every push to `master` publishes a release, also when it changes only the documentation. The first line of the last commit in the push selects the version:

- `[major]` in the first line: major
- `[minor]` in the first line: minor
- anything else: patch

[`release.yml`](.github/workflows/release.yml) commits the new version to `Resources/Info.plist` and the section of the release to `CHANGELOG.md` itself, so do not change them by hand, and pull before your next push. The release notes are the changelog fragments since the previous release. A release without a fragment lists its commits.

Put `[major]` or `[minor]` on the last push. GitHub keeps only one waiting run, and a release stops if `master` moves on before it publishes. In both cases the newest push makes the release, and only its last commit selects the version.

### When Apple checks the app

The release is a pre-release first. [`notarize.yml`](.github/workflows/notarize.yml) waits up to 6 hours for Apple and then makes it a normal release. If that fails, the release stays a pre-release, and the log of the failed job says why:

- **Timeout, or no runner:** re-run the failed jobs.
- **Key or API error:** fix the secrets, then re-run the failed jobs.
- **Rejected:** read the log, fix the cause and push again. Delete the pre-release or leave it.

A re-run works for 3 days after the build. After that, push again.

A version that is already published is never replaced. If its release run is started again, it stops.

### macOS signing

A release fails until this setup exists:

1. Create the GitHub environment `release-signing` with a branch rule that allows only `master`. Do this before you add a secret. GitHub also creates the environment by itself, without the rule, when a workflow first names it.
2. Add these secrets to that environment:
   - `MACOS_CERT_P12`: the Developer ID Application certificate with its private key as a `.p12` file, in base64
   - `MACOS_CERT_PASSWORD`: the password of that file
   - `APPLE_API_KEY_P8`: an App Store Connect team key with the Developer role, in base64
   - `APPLE_API_KEY_ID` and `APPLE_API_ISSUER_ID`: the two IDs that App Store Connect shows for that key
3. Add `valksor/sleepky/.github/workflows/release.yml@refs/heads/master` to the workflows that can use the org runner group `signing`.
4. If a rule protects `master`, let GitHub Actions push to it. The release commits the new version there.

The signing runner is a Mac that is also used for other work. For that reason the `sign` job runs no code from this repository and does not start the app. Pushes to `master` run their tests, coverage, build and the wait for Apple on the same Mac, through the runner `macos-arm`. Pull requests must never run on it: their jobs use hosted runners. Keep the approval for all external contributors on, and do not approve a run that changes `runs-on`.
