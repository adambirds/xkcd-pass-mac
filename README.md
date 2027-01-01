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

On iPhone or iPad? Get
[WordPass on the App Store](https://apps.apple.com/app/wordpass/id6752422974).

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
- **Streamer mode**: while the screen is being shared or recorded by any
  app (a TeamViewer or AnyDesk session, macOS Screen Sharing, a Zoom or
  Teams share, a recording, OBS capturing the display), or while OBS,
  Streamlabs, Ecamm Live or another streaming app is open, passphrases,
  history, keychain passwords and accounts are hidden on screen; Copy and
  Save still work. Capture is detected with the same signal as macOS's
  purple recording indicator (checked every second), so remote access tools
  that run all day only count while someone is connected. The windows also
  ask macOS to leave them out of screen capture. Choose the apps, or turn it
  always on or off, in Settings → Streamer, the Passphrase menu or the menu
  bar. The `xkcdpass` command follows it too: on a terminal it copies
  instead of printing (use `--show` to print, or pipe the output).
- **Menu bar and hotkey**: ⌃⌥⌘G from any app generates a passphrase and
  copies it. The menu bar item does the same and lists recent ones.
- **Updates**: release builds update themselves from GitHub releases.

Every random choice uses the system's cryptographically secure generator.
Digits at the end can start with 0, so each one adds the full log₂10 bits
(the CLI never picks a leading zero).

## Command line

The app includes `xkcdpass`, a command-line version with the same flags as
the Python [xkcd-pass](https://github.com/adambirds/xkcd-pass-python), plus
the app's profiles, clipboard and Keychain. Install it from Settings →
Command Line, which links `/usr/local/bin/xkcdpass` to the tool inside the
app, so it updates with the app.

```
$ xkcdpass
DenotePetroleumMournfulStoreroom47

$ xkcdpass -d _ -c 3 --min 5 --max 7 --padding-digits-num 4
Crisped_Harsh_Relearn_Chemist9839
Brittle_Deacon_Banker_Amigo4544
Ambush_Emptier_Antsy_Walrus2442
```

| Option | What it does |
| --- | --- |
| `-n`, `--numwords N` | Number of words (default 4) |
| `--min N`, `--max N` | Word length range (default 5–9) |
| `-w`, `--wordfile LIST` | `eff-long` (default), `eff-short`, `eff-special` or a file path |
| `-v`, `--valid-chars REGEX` | Only words made of matching characters, e.g. `'[a-z]'` |
| `-C`, `--case CASE` | `first`/`capitalize` (default), `lower`, `upper`, `alternating`, `random` |
| `-d`, `--delimiter DELIM` | Put DELIM between words |
| `--random-delimiter symbol\|digit` | A random symbol or digit between words |
| `--padding-digits-num N`, `--no-padding-digits` | Digits at the end (default 2) |
| `--symbol` | Add a random symbol at the end |
| `-c`, `--count N`, `-s`, `--separator SEP` | Several passphrases, separated by SEP (default newline) |
| `-i`, `--interactive` | Ask for the number of words, then offer passphrases until you accept one |
| `-V`, `--verbose` | Word list size, entropy and crack time, on stderr |
| `-p`, `--profile NAME` | Start from an app profile (`current` = the app's current settings); other flags override it |
| `--list-profiles` | List the app's profiles |
| `--json` | JSON output with entropy |
| `--copy` | Copy to the clipboard, hidden from clipboard managers |
| `--show` | Print even while streamer mode is on (it otherwise copies instead) |
| `--save NAME`, `--save-website URL`, `--account USER`, `--replace` | Save to the login keychain, like the app |

Shell completion: `xkcdpass --generate-completion-script zsh` (or `bash`,
`fish`).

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
swift run xkcdpass-cli -- -c 3     # the command-line tool
```

Local builds are **XKCDPass Dev**: a separate app with a DEV icon and its
own settings and history. They never update themselves.

The word lists live in `Resources/WordLists/`. After changing them, run
`./scripts/generate-wordlists.sh` to regenerate
`Sources/PassphraseKit/WordListData.swift`.

## iOS app

`ios/` holds WordPass, the iPhone and iPad version, available on the
[App Store](https://apps.apple.com/app/wordpass/id6752422974). It shares the
generator, profiles and Keychain code with the Mac app and needs iOS 17 or
later. The project file is generated with
[XcodeGen](https://github.com/yonaskolb/XcodeGen):

```bash
cd ios && xcodegen && open WordPass.xcodeproj
```

Run it from Xcode to use the test App Store in `WordPass.storekit`. The
launch argument `-debugPro` unlocks Pro in debug builds.

## Layout

| Path | What it is |
| --- | --- |
| `Sources/PassphraseKit` | The generator: word lists, options, case and padding rules, entropy |
| `Sources/XKCDPassCore` | Shared by the app and CLI: profiles and saved settings, Keychain, concealed pasteboard |
| `Sources/XKCDPass` | The SwiftUI app: windows, menu bar, clipboard, hotkey, updates |
| `Sources/XKCDPassCLI` | The `xkcdpass` command (built as `xkcdpass-cli`, bundled as `Contents/Helpers/xkcdpass`) |
| `ios/` | WordPass for iPhone and iPad: app, widgets and tests |
| `Tests/` | Unit tests for the generator and the CLI's options |
| `scripts/` | App bundle build, icon drawing and word list generation |

## Releasing

### Mac app

Push a version tag:

```bash
git tag v1.0.0 && git push origin v1.0.0
```

`.github/workflows/release.yml` builds the app with the Developer ID
certificate, notarises the app and the DMG, and publishes a GitHub release
with the DMG, a Sparkle update zip and `appcast.xml`. The signing
certificate, App Store Connect key and Sparkle update-signing key come from
Infisical through GitHub OIDC; nothing is stored in the repository.

### WordPass

Push an `ios-v` tag:

```bash
git tag ios-v1.0.0 && git push origin ios-v1.0.0
```

`.github/workflows/ios-release.yml` builds WordPass, signs it for the App
Store and uploads it to TestFlight, with credentials from Infisical in the
same way. Submit it for review in App Store Connect. The distribution
certificate and both provisioning profiles expire on 28 December 2027.

## Licence

MIT (see `LICENSE`). The idea and the original generator come from
[redacted/XKCD-password-generator](https://github.com/redacted/XKCD-password-generator),
under the BSD licence in `LICENSE.BSD`. The EFF word lists are
[CC BY 3.0](https://creativecommons.org/licenses/by/3.0/us/) from the
[Electronic Frontier Foundation](https://www.eff.org/dice).
