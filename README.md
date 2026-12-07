<div align="center">

**[English](README.md)** · [한국어](README.ko.md) · [日本語](README.ja.md) · [简体中文](README.zh-CN.md)

# Ieum · 이음

**Live captions and translation for meetings, between English, Korean, Japanese and Chinese. On your Mac, fully offline.**

Read what the other side says in your language, while they read what you say in theirs.

> 🫥 **Invisible when you share your screen.** The captions are hidden from screen sharing and recording by default, so the people on the other side of a Zoom, Meet or Teams call do not see your translation bar, nor Ieum's settings and other windows. Checked with ScreenCaptureKit on macOS 26 only (not on macOS 14 or 15, and not inside every app; a single shared window and system dialogs are not covered, so try a test call first; you can turn it off in Settings). And when your pointer comes near the bar, it turns see-through and lets your clicks pass to the window behind, or steps to the other edge of the screen.

![Ieum demo: Japanese speech becomes Korean subtitles on the Mac, offline](docs/images/demo.gif)

![Platform](https://img.shields.io/badge/platform-macOS%2014%2B-lightgrey?logo=apple&logoColor=white)
![Swift](https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white)
![Build](https://img.shields.io/badge/build-Swift%20Package%20Manager-blue)
![Tests](https://img.shields.io/badge/tests-336%20passing-brightgreen)
![Privacy](https://img.shields.io/badge/privacy-100%25%20on--device-success)
![Languages](https://img.shields.io/badge/languages-English%20%C2%B7%20%ED%95%9C%EA%B5%AD%EC%96%B4%20%C2%B7%20%E6%97%A5%E6%9C%AC%E8%AA%9E%20%C2%B7%20%E4%B8%AD%E6%96%87-informational)
![License](https://img.shields.io/badge/license-Apache%202.0-blue)
![Version](https://img.shields.io/badge/version-0.18.6-orange)

[Features](#features) · [Install](#install) · [Usage](#usage) · [Documentation](#documentation) · [Architecture](#architecture) · [Build](#build-from-source) · [Performance](#performance) · [Troubleshooting](#troubleshooting)

</div>

---

## Why Ieum

*Ieum* (이음) means "to connect". It is built for meetings across languages: English, Korean, Japanese and Chinese, in any pair.
The other side talks and you read your language. You answer in yours and they read theirs.

- **Nothing leaves the Mac.** Recognition uses Apple's Speech framework and translation uses Apple's Translation framework, both on-device. No account and no cloud. The only network request is an optional once-a-day check for a newer version (no audio, text or identifiers; off in Settings).
- **Low delay.** In English and Korean the first words appear about half a second after you start speaking and then follow word by word; a finished sentence is translated about a second later. Japanese and Chinese are shown sentence by sentence.
- **Made for the table.** A large subtitle bar you can read from across the room, a transcript you can scroll back through, and a script saved for after the meeting.

## Features

| | |
|---|---|
| **What's new tour** | After an update, a short animated tour shows what changed since the version you last used. Settings → About reopens it. |
| **Updates** | Once a day Ieum checks for a newer version and asks before installing. It downloads the update, verifies the SHA-256, the developer signature and Apple's notarization, then replaces itself and reopens. |
| **Try it** | A built-in test plays a sentence through the speakers and shows it come back as captions and a translation, so you know it works before the meeting. Nothing is saved. |
| **Languages** | English, Korean, Japanese and Chinese (Simplified). Pick the language you hear and the language you read, any two of them (or none, for captions only). Turn on *Both sides speak* and Ieum detects the language of each sentence and translates it into the other. Japanese and Chinese recognition models are downloaded by macOS the first time you use them. Before you start, one choice decides whether you want a **translation** or only **captions** in one language, and the languages are one pill such as *English → 한국어* with the usual routes one click away. |
| **Words as they are spoken** | (English and Korean) The first words appear about half a second after you start speaking, then word by word. A second recognizer shows them early; the more accurate one confirms each sentence. |
| **Subtitle bar** | Large text for reading at a glance. Lines, text size, background style and opacity are adjustable. It can stay above every window or behave like an ordinary one, and it can be click-through. |
| **Reply helper** | Stuck for a word while you must answer? Press **⌃⌥R** (or the reply-arrow button on the bar), write what you mean in the language you read, and get a sentence to read out in the other side's language, right beside the bar. It is the on-device translation run the other way, so nothing leaves the Mac. With Apple Intelligence the sentence is then smoothed to sound natural (a smoothed sentence is only used when it keeps the questions, numbers and names; the literal translation stays visible). One click copies it, for the Zoom or Teams chat. The mic button lets you say it quietly instead. Hidden from screen sharing like the bar. |
| **Screen-share safe** | Hidden from screen sharing and recording by default (`sharingType = .none`), checked with ScreenCaptureKit on macOS 26: `Scripts/check-share-safe.swift` repeats the check on your Mac. Sharing a single window is not affected. Settings → Display → Screen sharing turns it off. |
| **Steps aside** | When the pointer comes near the bar while captions run, it turns see-through and lets clicks pass to the window behind (default), or moves to the opposite edge of the screen. The buttons at its right end stay solid. Settings → Display. The bar waits until the pointer has settled on it, so passing by does not blink it, stays readable while see-through, and turns solid again when the pointer rests on it for a few seconds (you are reading, not aiming at what is behind). The dot at its left end is the handle for moving it and stays solid, and holding **Option (⌥)** keeps the whole bar solid when you want to click it. |
| **Transcript panel** | Timestamped scrollback with selectable text and auto-scroll. The spoken sentence and its translation each carry a language label (EN, KO). The minutes open as a view of their own, with a way back. |
| **Meeting vocabulary** | Names and jargon you list are corrected in the transcript before it is translated. Ieum nudges you to fill it in: a tip before your first meeting while the list is empty (it can be switched off), and after a meeting a card with the names and product words that came up and are not listed yet, one tap each. The words are found on the Mac from the meeting's own text. |
| **Saved scripts** | One file per meeting: `[HH:mm:ss] text` with `→ translation` lines, and `[EN]`/`[KO]` tags when both sides speak. The time on each line is when the sentence was **spoken**. Listed in Settings → Transcripts. The screen says it too: the panel shows *Saving automatically* while captions run and *Saved* after they stop (click it to see the file in Finder), the idle bar says *Transcript saved*, the empty panel explains where words are kept (never the audio), the ⋯ menu has *Show transcript in Finder*, and a red badge on the bar says when the file can no longer be written. |
| **New conversation** | The button above the transcript (and **New conversation** in the ⋯ and menu-bar menus) saves what was said in its own file and starts a clean screen and a new file. If captions were running they start again at once, with a short gap in listening. Nothing is deleted: the earlier conversation stays under Settings → Transcripts, ready to be named, exported or turned into minutes. |
| **Pause** | **⌃⌥P** (or *Pause captions* in the ⋯ and menu-bar menus) pauses listening without ending the conversation: what is said meanwhile is neither recognized nor written down, and pressing it again carries on in the same transcript. A banner says it is paused and has the *Resume* button. Not available for calls. |
| **Mark a moment** | **⌃⌥M** (or *Mark this moment* in the ⋯ and menu-bar menus) marks what was just said, to come back to it: the sentence being spoken once it is finished, otherwise the last one. Every line in the transcript panel has a star to mark or unmark it, also after the captions stopped. Marks are kept in the transcript file (`[HH:mm:ss] ★`), shown with ★ in Markdown exports, and listed word for word under *Marked during the meeting* in the minutes draft. |
| **Name and export** | **Rename…** gives a meeting a name (“Budget meeting”) instead of a timestamp, and the exported files beside it follow. **Export** turns a script into subtitles (`.srt` with the original and the translation, translation only, or `.vtt`) or Markdown notes (`.md`). |
| **Situations** | Choose **Conversation**, **Meeting** or **Seminar** (the pill at the top of the transcript panel and on the idle subtitle bar, or in the ⋯ menu, the menu bar and Settings). The choice decides what is offered: a seminar is only listened to, so there is no both-sides mode and no call source; a conversation is in the room and starts with both sides speaking; a meeting offers every sound source. It also decides the shape of the notes. |
| **Meeting minutes draft** | **Only on Macs with Apple Intelligence (macOS 26).** On other Macs the item is not shown. The prompt at the bottom of the panel when you stop the captions (also the ⋯ and menu-bar menus, and **Export → Meeting minutes draft**) has the on-device language model (Apple Intelligence, macOS 26) write a summary, decisions and action items into `<name>-minutes.md`, in the language you read. Every point cites the transcript lines it came from, and a point without a source is marked. It is a draft to check, not a record: the small on-device model sometimes lists a question as a decision or drops who and when. Nothing leaves the Mac; the item is greyed out with the reason when Apple Intelligence is not available. |
| **Calls: who said what** | Choose *Call (microphone + system audio)* and Ieum reads the other side (system audio) in their language and you (microphone) in yours, labels every line *Me* or *Them*, and translates both ways. Needs macOS 26. Headphones work best; with speakers an echo filter keeps the other side from showing up as you. |
| **Audio sources** | Microphone (the system default or a specific one, such as a USB microphone or a speakerphone), or system audio (video calls, recordings) through ScreenCaptureKit. Chosen before you start, beside the language choice (the buttons *Microphone / System audio / Call* show what the situation offers, with the microphone pill under them), and in the ⋯ and menu-bar menus. |
| **Sound check** | While captions run, a small level meter beside the status dot shows that sound arrives. If nothing is heard for a few seconds, speech stays too quiet, or the sound distorts, Ieum says what is wrong and what to try (unmute, choose another microphone, move closer, turn the volume down), on the panel and on the subtitle bar. It only looks at the loudness of the sound, on the Mac. |
| **Menu bar app** | Lives in the menu bar, with global shortcuts and open-at-login. It also has a Dock icon and shows in ⌘Tab, so you can bring it forward like any app (Settings → General → *Show in the Dock and ⌘Tab* turns that off). A power button beside the ⋯ menu on the bar and the panel quits the whole program (it asks first while captions run), in case the menu bar is full and hides the icon. |
| **Start offer** | When Zoom, Teams, Webex, FaceTime or Skype comes to the front while captions are off, Ieum asks once whether to start them (*Start captions / Not now / Don't ask for this app*), so the first minutes of a meeting are not missed. It asks again for the same app only after 30 minutes, and only looks at which app is in front, on the Mac. Settings → General turns it off. |
| **Korean and English interface** | Including a first-run permission check. |
| **Command-line tool** | `caption-cli` runs the same recognizer in a terminal (text or JSON Lines). |

## Requirements

| | Minimum | Needed for |
|---|---|---|
| macOS | 14 | Captions with the legacy recognizer |
| macOS | 26 | The fast recognizer (`SpeechAnalyzer`) |
| macOS | 26.4 | Conversation mode and offline translation |
| Hardware | Apple silicon | The release build is `arm64` |

Language models are downloaded by macOS the first time you use a language. After that everything works offline.

## Install

**From a disk image.** Open `Ieum.dmg`, drag Ieum to Applications and start it. Ieum appears in the menu bar and a short setup screen asks for the permissions below.

**With Homebrew.** `brew install --cask stoneidev/tap/ieum` (the cask lives in [stoneidev/homebrew-tap](https://github.com/stoneidev/homebrew-tap)).

**From source.** See [Build from source](#build-from-source).

### Permissions

| Permission | Why | When it is asked |
|---|---|---|
| Microphone | Hear the room | First start |
| Speech Recognition | On-device recognition | First start |
| Screen & System Audio Recording | Only for the *system audio* source | First time you pick that source |

After turning a permission on in System Settings, quit Ieum completely and open it again.

## Usage

1. Click the Ieum icon in the menu bar (or open the panel) and, before you start, choose the situation, **Translate** (one pill: *English → 한국어*) or **Captions only** in one language, and where the sound comes from (microphone, system audio or call).
2. Press **⌃⌥S** (or *Start* in the menu). The subtitle bar appears at the bottom of the screen.
3. Press **⌃⌥D** to switch between the subtitle bar and the transcript panel.
4. Press **⌃⌥S** again to stop. The script is saved to `~/Documents/Ieum Transcripts`.
5. Afterwards, open **Settings → Transcripts**: **Rename…** gives it a name (right after stopping, **Name this meeting…** in the menu does the same), and **Export** makes subtitles (`.srt`, `.vtt`) or Markdown notes next to it. Subtitle time 0 is the moment captions were started, so starting Ieum together with a recording lines them up.

### Shortcuts

| Shortcut | Action |
|---|---|
| ⌃⌥S | Start / stop |
| ⌃⌥H | Show / hide the overlay |
| ⌃⌥D | Subtitle bar ↔ transcript panel |
| ⌃⌥L | Swap the translation direction |
| ⌃⌥P | Pause / resume listening |
| ⌃⌥M | Mark this moment |

### Settings

General (languages,  audio source, open at login, global shortcuts, interface language) · Display (bar or panel, lines, text size, translation layout, background and opacity, click-through) · Vocabulary · Transcripts · About.

### Command line

```sh
caption-cli --locale en-US                       # live captions from the microphone
caption-cli --locale ko-KR --format jsonl        # machine-readable output
caption-cli --source system --locale en-AU       # captions for what the Mac is playing
caption-cli --word Kubernetes --word Siobhan     # favor names and jargon
caption-cli --list-locales                       # supported on-device locales
```

Press Ctrl+C to stop. Pending text is flushed first. Run `caption-cli --help` for every option.

## Documentation

| | |
|---|---|
| [User guide (한국어)](docs/USER-GUIDE.md) | Install, modes, reading the screen, settings, vocabulary, shortcuts, troubleshooting, with screenshots |
| [Product requirements (한국어)](docs/PRD.md) | What Ieum is for, requirements with acceptance criteria, decisions with their evidence, known limits |
| [Benchmarks](docs/BENCHMARKS.md) | Latency and accuracy measurements, and experiments that were tried and dropped |
| [UX review (한국어)](docs/UX-REVIEW.md) | Findings and decisions behind the interface |
| [AGENTS.md](AGENTS.md) | For anyone continuing the work: repository map, commands, rules that came from mistakes, release runbook |

![The transcript panel: each sentence with its translation](docs/images/panel.png)

## Architecture

```mermaid
flowchart LR
    subgraph Capture
        MIC[Microphone]
        SYS[System audio<br/>ScreenCaptureKit]
    end
    MIC --> SH[SharedAudioCapture]
    SYS --> SH
    SH --> EP[EndpointDetector<br/>pause finalization]
    SH --> EN[Recognizer: English]
    SH --> KO[Recognizer: Korean]
    EN --> AR[LanguageArbiter<br/>confidence x plausibility]
    KO --> AR
    AR --> VC[VocabularyCorrector]
    VC --> TP[TranslationPipeline<br/>ordered finals, latest-wins interims]
    TP --> UI[Overlay<br/>subtitle bar / transcript panel]
    VC --> SR[ScriptRecorder]
    TP --> SR
    EP -.-> EN
    EP -.-> KO
```

- **Recognizers** use `SpeechAnalyzer`/`SpeechTranscriber` on macOS 26 and fall back to `SFSpeechRecognizer`.
- **Conversation mode** runs one English and one Korean recognizer on the same audio. `LanguageArbiter` picks the language per sentence from recognizer confidence and `NaturalLanguage` plausibility, and releases sentences in spoken order.
- **Translation** uses the Apple Translation framework. Final sentences are translated in order; interim text is translated latest-wins, so a slow request never blocks newer speech. Late results from an older utterance are discarded.
- **Vocabulary** correction runs after recognition, because Apple's `SpeechTranscriber` ignores contextual strings.
- **Languages** are plain rules in `MeetingSetup`, kept apart from the UI.

### Source layout

One Swift package, domain folders inside each target (see [STRUCTURE.md](docs/STRUCTURE.md)).

| Path | What |
|---|---|
| `Sources/CaptionCore` | Audio capture, recognizers, conversation arbitration, translation pipeline, transcript recorder. Shared by everything below. |
| `Sources/OverlayApp` | The menu-bar app: overlay windows, settings, setup. Builds the product `Ieum`. |
| `Sources/CaptionCLI` | Command-line recognizer, product `caption-cli`. |
| `Sources/CaptionBench` | Benchmark tool, product `caption-bench`. |
| `Tests/CaptionCoreTests` | Unit tests for the core library (Swift Testing); folders mirror CaptionCore domains. |
| `Resources` | Info.plists, entitlements, app icon. |
| `Benchmarks` | Audio generation, reference texts, runner, results. |
| `site` | The product website, static HTML deployed to Cloudflare Pages (`npx wrangler pages deploy site --project-name ieum`). |
| `docs` | [UX review](docs/UX-REVIEW.md), [benchmark notes](docs/BENCHMARKS.md), [package layout](docs/STRUCTURE.md). |

## Build from source

Requires Xcode 26 (Swift 6) on Apple silicon.

```sh
make build        # caption-cli, ad-hoc signed
make app          # .build/app/Ieum.app, ad-hoc signed, runs on this Mac only
make test         # 394 tests
make clean
```

Open the result with `open .build/app/Ieum.app`.

### Signed and notarized release

You need a *Developer ID Application* certificate and a `notarytool` keychain profile
(`xcrun notarytool store-credentials`).

```sh
make app-release SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" NOTARY_PROFILE=<profile>
make dmg         SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" NOTARY_PROFILE=<profile>
```

`make app-release` signs with the hardened runtime, submits to Apple, staples the ticket and runs a Gatekeeper check.
`make dmg` packages the app that is already in `.build/app`, so the stapled ticket is kept.

The bundle id is `today.calmwork.ieum` (reverse of `ieum.calmwork.today`), set in `Resources/App/Info.plist`. Use your own reverse-DNS id if you fork the project.

## Performance

Measured with `make bench`, which plays synthesized speech through the real engines in real time (version 0.2.0, Apple silicon, macOS 26.6):

| Metric | Result |
|---|---|
| First text after speech starts | about 1.0 s |
| Final text after speech ends | about 0.9 s |
| Final sentence translated | about 1.2 s later |
| Conversation mode, right language chosen | 100 % (4 of 4 sentences, English and Korean mixed) |
| CPU while running | 2–4 % |
| Memory | about 25 MB |

These numbers come from clean synthesized speech, not a real room. Distant speakers, crosstalk and echo will be worse.
`make bench LABEL=<name> [BASELINE=<earlier label>]` writes `Benchmarks/results/<name>.md`. See
[docs/BENCHMARKS.md](docs/BENCHMARKS.md) for what changed between versions and what the numbers do not tell you.

## Troubleshooting

| Symptom | What to do |
|---|---|
| The app asks for a permission again | Turn it on in System Settings, then quit Ieum completely and reopen it. After re-signing the app, remove it from the permission list and add it again. |
| No system audio | Allow *Screen & System Audio Recording*, then reopen the app. A sleeping display also stops capture. |
| Translation does not appear | Needs macOS 26.4 or later. A translation language that is not on the Mac yet can be downloaded once from the ⋯ menu > *Permissions and setup…* > *Download language* (needs a network), or in System Settings > General > Language & Region > Translation Languages. |
| Captions are slow or missing | Check the status chip: it shows *listening*, *idle* or an error with the next step. |
| A name keeps being misheard | Add it under Settings → Vocabulary. |

## Privacy

Audio is processed in memory on the Mac and is never written to disk. Only text is saved, as the meeting script, in the folder shown in Settings.
The only network request Ieum makes is the optional update check: once a day it reads `https://ieum.calmwork.today/latest.json` (a few hundred bytes). Nothing else is sent, and an update is downloaded and installed only after you say yes. Turn the check off in Settings → General and the app makes no requests at all. After a few meetings Ieum asks once, after the meeting has ended, whether it earned a ☕ [coffee](https://buymeacoffee.com/stoni); the count is kept on the Mac, nothing is sent, the page opens only when you click, and the reminder can be switched off in Settings. macOS may download a language model the first time you use a language.

## Status

Version 0.18.6. Not yet verified: use in a real meeting room with several speakers, behavior on macOS earlier than 26, and notarized builds under the Ieum name.

## License

Ieum is licensed under the [Apache License 2.0](LICENSE). You may use it freely, at work or at home, and modify and redistribute it. The name "Ieum" and its logo are not part of the license (see [NOTICE](NOTICE)).

The fonts on the website (Plus Jakarta Sans, Noto Sans KR) and the app's own windows (Ieum Sans, a renamed subset of Pretendard) are under the SIL Open Font License; see `site/fonts` and `Resources/App/Fonts`.
