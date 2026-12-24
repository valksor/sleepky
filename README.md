# Sleepky

A menu bar switch that turns your Mac's keyboard off, so you can clean it without typing.

1. Click the pillow in the menu bar and switch **Keyboard** off. The icon changes to a lock.
2. Clean the keys.
3. Click the lock and switch **Keyboard** on.

<img src="docs/panel.png" width="260" alt="The Sleepky panel with the Keyboard switch, About Sleepky and Quit Sleepky">

The trackpad and mouse keep working the whole time. Sleepky has no Dock icon, stores no data and never uses the network.

## Install

With [Homebrew](https://brew.sh), from the [Valksor tap](https://github.com/valksor/homebrew-tap):

```sh
brew install --cask valksor/tap/sleepky
```

Or download `Sleepky-<version>.dmg` from the [latest release](https://github.com/valksor/sleepky/releases/latest), open it and drag Sleepky to Applications. Eject the disk image, then open Sleepky from Applications. Every release also has the app as a `.zip` file, and releases up to 0.1.1 have only that.

You need macOS 15 or later. The first start needs internet, because macOS checks with Apple that the app is notarized. After that, Sleepky works offline. If you open Sleepky again while the keyboard is on, it shows its panel.

GitHub builds the app, and our own Mac signs it. To check that the download comes from this repository's release workflow, use the [GitHub CLI](https://cli.github.com):

```sh
gh attestation verify Sleepky-<version>.dmg --repo valksor/sleepky --signer-workflow valksor/sleepky/.github/workflows/release.yml --source-ref refs/heads/master
```

### Build it yourself

You need the Xcode Command Line Tools (`xcode-select --install`).

```sh
git clone https://github.com/valksor/sleepky.git
cd sleepky
make install
```

This builds the app, copies it to `/Applications/Sleepky-dev.app` and opens it. It does not change a release in `/Applications/Sleepky.app`, and both can run at the same time. Sleepky-dev needs its own [permission](#permission).

Before, `make install` wrote to `/Applications/Sleepky.app`. If you have such a build there, delete it or replace it with the release.

## Permission

macOS requires a permission for any app that blocks keys. The first time you switch the keyboard off, Sleepky asks for it. Allow it in System Settings > Privacy & Security, then use the switch again.

| macOS | Setting |
|---|---|
| 15 to 27.2 | **Accessibility**: turn on Sleepky |
| 27.3 and later (not tested yet) | **System & App Protection Override**: add Sleepky and choose **Override System Protections**. **Choose Apps** is not enough |

This permission is powerful: an app that has it can read what you type and control other apps. Sleepky never reads which key you press. It checks only the kind of event and a marker on its own test event. The code that does this is in [`KeyBlock.swift`](Sources/Sleepky/KeyBlock.swift) and [`EventPolicy.swift`](Sources/Sleepky/EventPolicy.swift).

If you built the app yourself, allow **Sleepky-dev** in the list, even though its panel says Sleepky. Without a signing certificate, macOS asks for the permission again after every rebuild. Remove the old Sleepky-dev entry from the list first. To avoid this, sign with your own certificate:

```sh
security find-identity -v -p codesigning
make install SIGN_IDENTITY=<certificate hash>
```

## Getting the keyboard back

The keyboard turns on when any of these happens:

- You switch it on with the trackpad or mouse. Sleepky never blocks them.
- 10 minutes pass.
- The Mac or its display sleeps, the screen locks, or you switch users. On most Macs, pressing Touch ID locks the screen.
- Sleepky quits, crashes or is killed. macOS then stops the blocking.
- Someone removes the permission. Sleepky checks this every second.
- You open Sleepky again, for example from Applications. Use this if the menu bar has no room for the icon.

Sleepky beeps when it turns the keyboard on because of the time limit or a problem, and the panel says why.

If the trackpad stops working while the keyboard is off, wait for the 10 minutes to end, press Touch ID, close the lid or connect a mouse. Hold the power button only as a last resort, because you lose unsaved work.

## Limits

- You need a trackpad or mouse to turn the keyboard on again. If you control the pointer with the keyboard (for example with Mouse Keys or VoiceOver), do not use Sleepky.
- The power button and Touch ID cannot be blocked.
- The Globe (Fn) key may still do its system action. You can turn that off in System Settings > Keyboard.
- The Caps Lock light may change.
- macOS does not let apps block keys while another app protects what you type, for example in a password field or with Secure Keyboard Entry in Terminal. Sleepky then turns the keyboard on, but keys can reach that app for up to a second.
- Before it shows the lock, Sleepky checks that it receives a test key. This does not prove that every key is blocked.

## Development

```sh
make test     # unit tests, no permission needed
make coverage # unit tests with line coverage per file
make build    # build/Sleepky.app
make install  # /Applications/Sleepky-dev.app, next to the release
make changelog # check the changelog, needs Node (version in .nvmrc)
make icon     # rebuild the app icon from Resources/AppIcon.png
```

Local builds show a mark after the version in About: `-local` when the clean checkout matches its Git upstream, and `-dirty` when it differs or Git cannot tell. Releases have no mark.

Every push to `master` publishes a release. [CONTRIBUTING.md](CONTRIBUTING.md) says how. [CHANGELOG.md](CHANGELOG.md) lists the releases.

## License

[BSD-3-Clause](LICENSE)
