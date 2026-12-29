# Folio

A native macOS app for reading lecture slides (PDFs) and collecting slides to
paste into Claude. Swift, SwiftUI and PDFKit.
Briefly explain important decisions to the owner.

## Rules

- No third-party libraries. Keep the code simple.
- Small git commits, one idea each.
- Step 1 never writes to a PDF. (Highlighting, a later step, is the only
  feature that may.)
- Don't build a later step until the owner asks for it.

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
- `Slide.swift`, `TrayModel.swift`, `TrayView.swift`: the tray
- `KeyListener.swift`: the S and left/right arrow keys
- `SlideExporter.swift`: PNG rendering, clipboard, cleanup

## Decisions

- **`ReaderModel` owns the `PDFView`.** PDFKit's viewer is an AppKit view that
  keeps its own state (page, zoom, selection). The model talks to it directly
  instead of copying that state into SwiftUI.
- **S and the arrow keys use a local key event monitor, not menu shortcuts**,
  so they can be ignored while a text field has focus.
- **The tray holds a PDF and page number per slide**, and spans several PDFs.
  Duplicates are detected by file path and page. It is not saved on quit.
- **Slide numbers are page positions in the PDF**, not printed numbers.
- **Copy all** writes PNGs to a new folder under the temporary directory and
  puts the file URLs on the clipboard. They must outlive the copy, or pasting
  fails; launch removes only folders older than a day.
- **Last page** is stored in UserDefaults by file path.
- **No App Sandbox**, because the later folder sidebar and notes need normal
  file access.

## Later steps (not built yet)

1. Text highlighting saved into the PDF: `PDFAnnotation` highlights made from
   `pdfView.currentSelection`, then `PDFDocument.write(to:)`.
2. Folder sidebar showing a normal folder on disk: shown in the left column
   with the thumbnails; a click calls `ReaderModel.open(_:)`.
3. One Markdown note per PDF, next to it: `Lecture 03.pdf` → `Lecture 03.md`.
4. Links from notes to slides: a link names a page and jumps to it through
   `ReaderModel`.
