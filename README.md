# XKCDPass

A native macOS app for strong, memorable passphrases, inspired by
[XKCD 936](https://xkcd.com/936/). It's the Mac version of the
[xkcd-pass](https://github.com/adambirds/xkcd-pass-python) command-line
tool, with the same defaults:

```
DenotePetroleumMournfulStoreroom47
```

Four capitalised words of 5–9 letters from the EFF long word list, then two
digits: easy to remember, hard to guess, and accepted by sites that want
upper case, lower case and a number.

## Features

- **Generator**: pick the number of words, word length range, word list
  (EFF long, short or special, or your own file), case style, what goes
  between words (nothing, a fixed separator, or a random symbol or digit),
  digits at the end and an optional trailing symbol. Words are coloured so
  you can read a passphrase at a glance.
- **Honest strength meter**: entropy in bits and an estimated time to crack,
  assuming the attacker knows your exact settings and makes 10 billion
  guesses a second offline.
- **More suggestions**: a few extra passphrases to choose from each time.
- **Profiles**: save sets of options and a word list under a name (it
  starts with Default, Easy to type, Strict sites and Maximum) and switch
  between them from the options pane, the Passphrase menu or the menu bar.
- **Save to Keychain**: keep a passphrase in your login keychain either
  - under a name (an application password: Wi-Fi, a disk image, an app), or
  - as a website login with its address and username (an internet password).

  **Saved in Keychain** lists what you've saved from the app, with copy,
  show, open website and delete.
- **History**: every passphrase you copy or save, searchable, with where it
  was saved. The history is stored encrypted in your login keychain, never
  in a plain file. Turn it off in Settings → Privacy to delete it.
- **Clipboard care**: copied passphrases are marked so clipboard managers
  don't save them, and the clipboard is cleared after a minute (or a time
  you choose) if it still holds the passphrase, and when you quit.
- **Menu bar and hotkey**: ⌃⌥⌘G from any app generates a passphrase and
  copies it. The menu bar item does the same and lists recent ones.
- **Updates**: release builds update themselves from GitHub releases.

Every random choice uses the system's cryptographically secure generator.
Digits at the end can start with 0, so each one adds the full log₂10 bits
(the CLI never picks a leading zero).

## Keyboard shortcuts

| Shortcut | Action |
| --- | --- |
| Space or ⌘R | New passphrase |
| ⌘↩ or ⇧⌘C | Copy it |
| ⌘S | Save it to the keychain |
| ⇧⌘G | Generate and copy |
| ⌘1 / ⌘2 / ⌘3 | Generate / History / Saved in Keychain |
| ⌃⌥⌘G | Generate and copy, from any app |

## Install

Download `XKCDPass-<version>.dmg` from the latest
[release](https://github.com/adambirds/xkcd-pass-mac/releases/latest), open
it and drag XKCDPass to Applications. Releases are signed and notarised by
Apple. XKCDPass then updates itself from GitHub releases; Settings →
Updates has the controls and a **Check for Updates…** button.

## Build and run

The app targets macOS 14 or later. To build from source, use Xcode 26 or
later (Swift 6.2 or later).

```bash
./scripts/build-app.sh            # builds dist/XKCDPass Dev.app
./scripts/build-app.sh --install  # installs it in /Applications instead
./scripts/build-app.sh --release  # builds dist/XKCDPass.app, as released
swift test                        # unit tests
swift run XKCDPass                # quick dev run (no app icon)
```

Local builds are **XKCDPass Dev**: a separate app with a DEV icon and its
own settings and history. They never update themselves.

The word lists live in `Resources/WordLists/`. After changing them, run
`./scripts/generate-wordlists.sh` to regenerate
`Sources/PassphraseKit/WordListData.swift`.

## Layout

| Path | What it is |
| --- | --- |
| `Sources/PassphraseKit` | The generator: word lists, options, case and padding rules, entropy |
| `Sources/XKCDPass` | The SwiftUI app: windows, menu bar, Keychain, clipboard, hotkey, updates |
| `Tests/PassphraseKitTests` | Unit tests for the generator |
| `scripts/` | App bundle build, icon drawing and word list generation |

## Releasing

Push a version tag:

```bash
git tag v1.0.0 && git push origin v1.0.0
```

`.github/workflows/release.yml` builds the app with the Developer ID
certificate, notarises the app and the DMG, and publishes a GitHub release
with the DMG, a Sparkle update zip and `appcast.xml`. The signing
certificate, App Store Connect key and Sparkle update-signing key come from
Infisical through GitHub OIDC; nothing is stored in the repository.

## Licence

GPL-3.0, like xkcd-pass (see `LICENSE`). Parts of the original generator
come from
[redacted/XKCD-password-generator](https://github.com/redacted/XKCD-password-generator)
under the BSD licence in `LICENSE.BSD`. The EFF word lists are
[CC BY 3.0](https://creativecommons.org/licenses/by/3.0/us/) from the
[Electronic Frontier Foundation](https://www.eff.org/dice).
