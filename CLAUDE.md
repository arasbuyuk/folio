# Folio

A native macOS app for reading lecture slides (PDFs) and collecting slides to
paste into an AI chat, with notes and practice cards. Swift, SwiftUI and PDFKit.
Briefly explain important decisions to the owner.

## Rules

- No third-party libraries. Keep the code simple.
- Small git commits, one idea each.
- Only `Highlighter.save` may write to a PDF, and only for highlights the
  person made. Everything else treats PDFs as read-only.
- Folio must work fully without notes. Never create a `.md` file unless the
  person starts a note. (`Prompts.md` is made only by saving in the prompts window.)
- When a feature is added or changed, update its entry in `HelpTopics.swift`.
- Anything that saves a file needs a test. Run the tests before committing.

## Build and run

Open `Folio.xcodeproj` in Xcode and press Cmd+R, or:

    xcodebuild -project Folio.xcodeproj -scheme Folio -derivedDataPath build.noindex build
    open build.noindex/Build/Products/Debug/Folio.app

Run the tests with Cmd+U, or:

    xcodebuild -project Folio.xcodeproj -scheme Folio -derivedDataPath build.noindex test

Keep build output in `build.noindex`: macOS search skips folders with that
ending, so only the installed Folio shows up there.

`./scripts/install.sh` builds Folio and puts it in the Applications folder. Run
it after finishing a change. If Folio is open, it shows an Update button instead.

Every file in `Folio/` is part of the app automatically (the project uses a
synchronized folder), so adding a Swift file needs no project change.

## Structure

Window
- `FolioApp.swift`: launch, the main and the help window, menu commands
- `ContentView.swift`: window layout, toolbar, keys, dialogs, drag and drop
- `KeyListener.swift`: single keys (S, H, X, E, 1-3, arrows, Space, Escape)
- `DividerGrip.swift`: a wider area for dragging the lines between panels
- `Updater.swift`: swaps in a newer Folio that waits on this Mac
- `OnlineUpdates.swift`: finds, checks and downloads new versions from GitHub
- `HelpTopics.swift`, `HelpView.swift`: the help window and its text
- `SidebarView.swift`: left column, switches between the views below

Reading
- `ReaderModel.swift`: the open PDF, current slide, Back, search, highlighting
- `PDFReaderView.swift`, `ThumbnailsView.swift`: wrappers around PDFKit views
- `FileMemory.swift`: last slide and recent PDFs; follows renamed files
- `Highlighter.swift`, `HighlightColor.swift`, `HighlightsView.swift`
- `FolderModel.swift`, `FolderView.swift`: the lectures folder
- `Rename.swift`: renaming a PDF or folder, its note and the links to it

Searching all lectures
- `LibraryIndex.swift`: the text of every PDF and note, kept up to date
- `TextReader.swift`: reads that text in the background, also from pictures
- `TextSearch.swift`, `SearchView.swift`: matching, and the results

Tray and AI chats
- `Slide.swift`, `TrayModel.swift`, `TrayView.swift`: the tray
- `SlideExporter.swift`: PNGs or one PDF, clipboard, cleanup
- `SnipView.swift`: dragging a box around part of a slide
- `Prompts.swift`, `PromptsEditor.swift`: the prompts, their file, and the window
  for editing them
- `AIAnswer.swift`: turns "Lecture 03, slide 14" in an answer into a link
- `Explanation.swift`, `ExplanationView.swift`: the AI's text about one slide

Notes and practice
- `NoteModel.swift`, `NoteView.swift`, `MarkdownEditor.swift`: the note
- `SlideLink.swift`: writing, reading and repairing links to slides
- `Card.swift`, `Schedule.swift`: reading cards from notes; when they return
- `PracticeModel.swift`, `PracticeView.swift`: a practice session, exam dates

`Info.plist` (offers Folio in Finder's "Open With") stays outside `Folio/`,
because everything in there is copied into the app.

## Decisions

- **`ReaderModel` owns the `PDFView`.** PDFKit's viewer is an AppKit view that
  keeps its own state (page, zoom, selection). The model talks to it directly
  instead of copying that state into SwiftUI.
- **Single keys use a local key event monitor, not menu shortcuts**,
  so they can be ignored while a text field has focus.
- **Clicks near a panel's line are moved onto it** (`DividerGrip`), because
  SwiftUI owns the split views and can't widen their grab area. The dragging
  itself stays macOS's own.
- **The tray saves paths and page numbers, never images**, so thumbnails follow
  highlights and moved PDFs. It spans several PDFs. Duplicates are detected by
  file path, page and snipped area.
- **The app says "AI", never the name of one**, because people use different ones.
  Limits differ too; those of Claude count, and hints mention the others.
- **Slide numbers are page positions in the PDF**, not printed numbers.
- **Copy all** writes PNGs to a new folder under the temporary directory and
  puts the file URLs on the clipboard. They must outlive the copy, or pasting
  fails; launch removes only folders older than a day.
- **Copying the tray with a prompt adds it as `Prompt.txt`**, because Safari
  hides plain text from a website when the clipboard also holds files. With 20
  or more slides they go into one PDF, since Claude takes 20 files per chat.
- **Files are remembered by path plus a macOS bookmark** (`FileMemory`, in
  UserDefaults). The bookmark finds a PDF again after a rename. It follows one
  file on disk, so it is renewed after saving highlights replaces the file.
- **The current slide is the one last jumped to**, for as long as all of it is
  visible; otherwise PDFKit decides. PDFKit alone picks the slide in the middle,
  which is the wrong one in a tall window.
- **No App Sandbox**, because the folder sidebar and notes need normal file
  access.
- **The folder is listed one level at a time** and read again when Folio comes
  to the front. Names in it change only through
  "Rename…".
- **"Rename…" keeps everything together** (`Rename`): it renames a PDF with its
  note, or neither, never replaces a file, and updates the links in all notes of
  the lectures folder. Then each model's `didRename` swaps the paths it remembers.
- **Notes are optional**: the panel is hidden until switched on, and
  `Lecture 03.md` is created only by "Start a Note". Edits save after a
  one-second pause. If another app changed the file meanwhile, Folio asks, or
  keeps both versions when there is no time to ask.
- **Explanations are sections of the note**, headed "Explanation of [slide 14](…)",
  and shown above the tray when their slide is on screen. The answer's own
  headings are made smaller, because the next `#` or `##` ends the section.
- **While an explanation is shown, the slide is zoomed to stay fully visible**,
  also when the column or window is resized. The earlier zoom returns when the
  right column closes, unless the person zoomed in between.
- **After a click on a slide link, a button leads back** to the slide with the
  link (`ReaderModel.linkStart`). It stays while turning pages. Back (Cmd+[)
  covers every kind of jump; this button only links.
- **E saves each part of an answer to its own slide**, split at headings such as
  "### Slide 21: Utility" (which the explaining prompt asks for). An answer
  without them goes to the slide on screen. "For the exam" at the end becomes
  an explanation of its own at the last slide.
- **Slide links are ordinary Markdown**: `[slide 14](Lecture%2003.pdf#page=14)`,
  relative to the note, so other apps understand them. After a rename
  in another app Folio offers to update them, and to rename the note; it never
  does so by itself.
- **Highlights go into the original PDF with no backup** (the owner's choice).
  Saving writes a new file, checks it and then swaps it in. It refuses if
  another app changed the PDF since it was opened, or if the PDF is protected.
- **Cmd+Z follows focus.** `ReaderPDFView` has its own undo history for
  highlights, and the note has its own for typing. Opening a PDF clears the
  highlight history. Undo saves to the PDF like any other highlight change.
- **The search index is a copy in Caches** and can be deleted at any time. Text
  recognition runs on the Mac with Apple's Vision; nothing is sent anywhere.
- **Search ignores capitals and accents, and treats Turkish "ı" as "i".**
- **Labels under copied slides, the prompts and `AIAnswer` all use the same
  form**, "Lecture 03, slide 14". Change them together. The explaining prompt
  leaves the name out (the owner's choice), so "Slide 14" alone is linked to the
  open PDF.
- **Prompts are edited in Folio but stay one Markdown file**, `Prompts.md` in
  `~/Library/Application Support/Folio`. It is the person's own file: saving
  refuses if another app changed it meanwhile. A line starting with "## " inside
  a prompt gets a backslash there, because "## " starts the next prompt.
- **Cards are `Q:` and `A:` lines in notes.** Code between ``` lines stays exactly
  as written. The schedule is kept in
  `~/Library/Application Support/Folio/practice.json` and finds a card by its
  question, so rewording a question makes a new card.
- **A wrong card returns in the same session and the next day**, whatever the
  second try. With an exam date, gaps are at most half the days left.
- **Releases are on GitHub** (`arasbuyuk/folio`). `./scripts/release.sh 1.1
  "What is new"` makes the files, and `--publish` puts them online: only when the
  owner says so. Friends download `Folio.dmg`; installed copies read
  `release.json` and download `Folio.zip`.
- **The update message shows once per version and closes only with its buttons**,
  because macOS would otherwise close it unread when another app comes to the
  front. Offline, Folio waits for a connection and says nothing.
- **Every release is signed with the owner's own key**, kept outside the
  repository in `~/Library/Application Support/Folio Release`. Folio refuses
  anything else. The key can never change after the first release.
- **Folio isn't notarized by Apple** (the owner's choice: it costs 99 USD a year).
  People have to allow it once in System Settings; the window of
  the download (`scripts/disk-image.swift`) and the README explain how. Updates don't need that, because Folio downloads them itself.
- **`install.sh` is for this Mac only.** It never replaces an open
  Folio. It leaves the new version in
  `~/Library/Application Support/Folio/Update.noindex`. The Update button saves
  everything, swaps the app and opens it again; it refuses if something can't be
  saved. Quitting swaps it too. Copies started from Xcode never update.
- **The test target compiles the app's files itself** (all except
  `FolioApp.swift`), so tests never start Folio or touch its settings.
