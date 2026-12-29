# Folio

A Mac app for studying with lecture slides and an AI chat. Read your PDFs, collect
slides in a tray, copy them into your AI chat together with a prompt, and keep
its explanations beside the slides they explain. Highlights, notes,
practice cards and search over all your lectures are built in.

## Install

Folio needs macOS 15 (Sequoia) or later.

1. Download [Folio.dmg](https://github.com/arasbuyuk/folio/releases/latest/download/Folio.dmg)
   and open it.
2. Drag Folio onto the Applications folder, then open it from there. macOS says
   that it could not verify Folio, because Folio is not registered with Apple.
   Click **Done**.
3. Open **System Settings > Privacy & Security**, scroll down, and click
   **Open Anyway** next to the message about Folio.

You do this only once. Later versions arrive through the blue **Update** button
in Folio.

## Good to know

- Highlights are saved into your PDF files themselves. Keep a copy of a PDF you
  want to leave untouched.
- Your files stay on your Mac. Folio goes online only to look for new versions
  on GitHub.
- **Help > Folio Help** explains every feature.

## How it was made

I designed Folio around the way I study: read a lecture, collect the slides I
don't understand, ask an AI, and keep the answer next to the slide. I decided
what it does and how it should behave, tried each version on my own lectures,
and changed what got in the way. Some of those decisions:

- Notes are optional, and no file is made unless you start one.
- Highlights go into the PDF itself, so other apps show them too.
- An answer about several slides is split up, and each part is kept with its
  own slide.
- The slide always stays fully visible beside its explanation.

The code was written by Claude, an AI assistant, following my decisions and
feedback. Its share is marked in the commits, and [CLAUDE.md](CLAUDE.md) holds
the rules and design decisions it works by.

Folio is made with Swift, SwiftUI and PDFKit, without third-party libraries.
Automated tests cover everything that saves a file.
