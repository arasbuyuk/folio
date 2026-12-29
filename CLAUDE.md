# Folio

A native macOS app for reading lecture slides (PDFs) and collecting slides to
paste into Claude. Swift, SwiftUI and PDFKit.
Briefly explain important decisions to the owner.

## Rules

- No third-party libraries. Keep the code simple.
- Small git commits, one idea each.
- Only `Highlighter.save` may write to a PDF, and only for highlights the
  person made. Everything else treats PDFs as read-only.
- Folio must work fully without notes. Never create a `.md` file unless the
  person starts a note.

## Build and run

Open `Folio.xcodeproj` in Xcode and press Cmd+R, or:

    xcodebuild -project Folio.xcodeproj -scheme Folio -derivedDataPath build build
    open build/Build/Products/Debug/Folio.app

Every file in `Folio/` is part of the app automatically (the project uses a
synchronized folder), so adding a Swift file needs no project change.

## Structure

- `FolioApp.swift`: launch, the single window, menu commands
- `ContentView.swift`: window layout, toolbar, search field, drag and drop
- `ReaderModel.swift`: the open PDF, current page, search, last-page memory
- `PDFReaderView.swift`, `ThumbnailsView.swift`: wrappers around PDFKit views
- `SidebarView.swift`: left column, switches between thumbnails and folder
- `FolderModel.swift`, `FolderView.swift`: the lectures folder
- `NoteModel.swift`, `NoteView.swift`, `MarkdownEditor.swift`: the note
- `SlideLink.swift`: writing and reading links to slides
- `Highlighter.swift`: adding, removing and saving highlights
- `Slide.swift`, `TrayModel.swift`, `TrayView.swift`: the tray
- `KeyListener.swift`: the S, H and left/right arrow keys
- `SlideExporter.swift`: PNG rendering, clipboard, cleanup

## Decisions

- **`ReaderModel` owns the `PDFView`.** PDFKit's viewer is an AppKit view that
  keeps its own state (page, zoom, selection). The model talks to it directly
  instead of copying that state into SwiftUI.
- **S, H and the arrow keys use a local key event monitor, not menu shortcuts**,
  so they can be ignored while a text field has focus.
- **The tray holds a PDF and page number per slide**, and spans several PDFs.
  Duplicates are detected by file path and page. It is not saved on quit.
- **Slide numbers are page positions in the PDF**, not printed numbers.
- **Copy all** writes PNGs to a new folder under the temporary directory and
  puts the file URLs on the clipboard. They must outlive the copy, or pasting
  fails; launch removes only folders older than a day.
- **Last page** is stored in UserDefaults by file path.
- **No App Sandbox**, because the folder sidebar and notes need normal file
  access.
- **The folder is listed one level at a time** and read again when Folio comes
  to the front. Nothing in it is moved or changed.
- **Notes are optional**: the panel is hidden until switched on, and
  `Lecture 03.md` is created only by "Start a Note". Edits save after a
  one-second pause. If another app changed the file meanwhile, Folio asks, or
  keeps both versions when there is no time to ask.
- **Slide links are ordinary Markdown**: `[slide 14](Lecture%2003.pdf#page=14)`,
  relative to the note, so other apps understand them. Renaming a PDF breaks
  links to it.
- **Highlights go into the original PDF with no backup** (the owner's choice).
  Saving writes a new file, checks it and then swaps it in. It refuses if
  another app changed the PDF since it was opened, or if the PDF is protected.
- **Cmd+Z follows focus.** `ReaderPDFView` has its own undo history for
  highlights, and the note has its own for typing. Opening a PDF clears the
  highlight history. Undo saves to the PDF like any other highlight change.
