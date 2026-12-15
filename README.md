<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="SafariExtension/Resources/images/icon-128-white.png">
    <img src="SafariExtension/Resources/images/icon-128.png" width="96" height="96" alt="Fixate icon">
  </picture>
</p>

<h1 align="center">Fixate</h1>

<p align="center">
  A bionic-style reader for iPhone and iPad.<br>
  Each word starts bold and fades to regular, giving your eyes a place to land.
</p>

![Fixate's reader on an iPhone: a post where the start of every word is bold and fades to regular](docs/reader-phone.jpg)

## What it does

Fixate adds **fixation points** to what you read. The first part of every word
is set in bold and fades out over a few letters (bold → semibold → medium),
while the rest stays regular. Your eyes jump from fixation to fixation instead
of reading letter by letter, which many people find makes long text feel
lighter and easier to skim.

You can use it three ways:

| | |
|---|---|
| **From any app** | Tap **Share** on a web page or link and choose **Fixate**. The article opens in a clean reader right inside the share sheet. |
| **Safari extension** | Bold any page in place, keeping the site's own look, or open its reader view, from the page menu in Safari's address bar. |
| **In the app** | Paste a link to read it in the reader, and set your preferences. |

<p align="center">
  <img src="docs/reader.jpg" width="49%" alt="A post opened in Fixate's reader inside the share sheet, with text size and read-aloud buttons">
  <img src="docs/share-sheet-fi.jpg" width="49%" alt="Fixate in the iOS share sheet, next to AirDrop, Messages and Mail">
</p>

### Features

- **Reader view** built on Mozilla Readability: just the article, without ads or clutter
- **Themes**: Auto, Light, Sepia and Dark
- **Adjustable text size**, and the bold fade can be switched off
- **Read aloud** with word-by-word highlighting and adjustable speed; tap any word to jump there
- **Long X posts**: shows the full text of posts that X cuts off for logged-out readers
- Typeset in **Inter**

On a Mac? See **[Fixate Reader](https://github.com/jonasleupe/fixate-reader)**,
the browser extension for Chrome, Dia, Arc, Edge, Brave and Safari.

## Setup

1. Install the app (see [Build](#build) below).
2. **Share sheet**: tap **Share** on a web page or link. If Fixate isn't in the
   row of apps, scroll to the end, tap **More** and add it to your favorites.
3. **Safari extension**: open **Settings → Apps → Safari → Extensions →
   Fixate**, turn it on and allow it on all websites. Then tap the page menu in
   Safari's address bar and choose **Fixate**.
4. **Better voices for read-aloud**: **Settings → Accessibility → Read & Speak
   → Voices**.

## Privacy

Fixate has no account, analytics or tracking, and it doesn't store what you read.

- **Pages come straight from the website.** When you share a link (rather than
  a page open in Safari), Fixate downloads that page itself to extract the
  article, just as a browser would.
- **One third-party service, for long X posts only.** X shows logged-out
  visitors only the first ~280 characters of long posts. When a shared post is
  cut off like that, Fixate asks [FxTwitter](https://github.com/FxEmbed/FxEmbed),
  a public open-source X mirror, for the full text. Only the post's ID is sent.
- **Read-aloud runs on your device**, using Apple's built-in speech.
- **Settings stay on your device**, shared between the app and its extensions
  through an App Group.

## Build

Requires Xcode 26 or later and iOS 26.

1. Open `Fixate.xcodeproj`. The project is generated from `project.yml` with
   [XcodeGen](https://github.com/yonaskolb/XcodeGen); run `xcodegen` after
   changing `project.yml`.
2. To run it under your own Apple developer account, change in `project.yml`:
   - `DEVELOPMENT_TEAM` to your team ID
   - `bundleIdPrefix` and the bundle identifiers (`com.jonasleupe.…`)
   - the App Group `group.com.jonasleupe.fixate` in all three targets

   then run `xcodegen`.
3. Build and run the **Fixate** scheme. It includes the share extension and
   the Safari extension.

## Project layout

```
App/              the app: home screen, settings and setup help
ShareExtension/   the share-sheet extension that opens the reader
SafariExtension/  the Safari web extension (bold in place, reader view, popup)
Shared/           reader UI, article extraction, read-aloud, settings, typography
Shared/Web/       Readability, the fixation engine (fixate.js), reader styles
Design/           the app icon source (Illustrator)
project.yml       XcodeGen project definition
```

`Shared/Web/fixate.js` is the fixation engine used by the reader, the share
extension and the Safari extension. The Mac browser extension in
[fixate-reader](https://github.com/jonasleupe/fixate-reader) uses the same engine.

## Credits

- [Mozilla Readability](https://github.com/mozilla/readability) extracts articles (Apache 2.0)
- [Inter](https://rsms.me/inter/) by Rasmus Andersson (SIL OFL 1.1)
- [FxTwitter](https://github.com/FxEmbed/FxEmbed) provides the full text of long X posts
