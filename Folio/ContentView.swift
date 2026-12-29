import PDFKit
import SwiftUI

struct ContentView: View {
    /// `@Bindable` lets controls such as the search field write to the model.
    @Bindable var reader: ReaderModel
    let tray: TrayModel
    let folder: FolderModel
    let note: NoteModel
    let index: LibraryIndex
    @Bindable var prompts: PromptStore
    let practice: PracticeModel
    /// Nil unless this is the Folio in the Applications folder.
    var updater: Updater?
    /// Where AI answers are pasted from. Tests use one of their own.
    var pasteboard = NSPasteboard.general
    @AppStorage("sidebarTab") private var sidebarTab = SidebarView.Tab.slides
    @State private var columns = NavigationSplitViewVisibility.all
    /// The whole right column.
    @State private var isTrayShown = true
    /// Whether the tray is open below an explanation.
    @AppStorage("showsTrayBelowExplanation") private var isTrayOpen = true
    @AppStorage("showsNotes") private var isNoteShown = false
    @State private var keys = KeyListener()
    @State private var dividers = DividerGrip()
    /// What is typed in the dialog that asks for slide numbers.
    @State private var slideNumbers = ""
    /// What is typed in the dialog that renames a PDF or folder.
    @State private var newName = ""

    var body: some View {
        NavigationSplitView(columnVisibility: $columns) {
            SidebarView(reader: reader, folder: folder, index: index, note: note,
                        onOpenResult: open, onAddToNote: addToNote)
                .navigationSplitViewColumnWidth(min: 170, ideal: 210, max: 400)
        } detail: {
            VSplitView {
                PDFReaderView(pdfView: reader.pdfView)
                    .overlay {
                        if reader.document == nil { emptyState }
                        if practice.isPracticing { practiceCover }
                    }
                    // The right column shows explanations, so say so if it is hidden.
                    .overlay(alignment: .topTrailing) {
                        if !isTrayShown && !explanations.isEmpty {
                            Button("Explanation", systemImage: "text.bubble") { isTrayShown = true }
                                .buttonStyle(.plain)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .background(.regularMaterial, in: .capsule)
                                .padding(12)
                        }
                    }
                    .overlay(alignment: .bottom) {
                        if let start = reader.linkStart, !practice.isPracticing { returnButton(to: start) }
                    }
                    .frame(minHeight: 200)
                    .layoutPriority(1)
                if practice.isPracticing {
                    PracticeView(practice: practice, onReveal: revealAnswer, onStop: stopPracticing)
                        .frame(minHeight: 220, idealHeight: 280)
                } else if isNoteShown {
                    NoteView(note: note, reader: reader, folder: folder)
                        .frame(minHeight: 160, idealHeight: 220)
                }
            }
        }
        .inspector(isPresented: $isTrayShown) {
            // Not a split view: that would forget its sizes on every slide
            // without an explanation.
            GeometryReader { column in
                VStack(spacing: 0) {
                    if !explanations.isEmpty {
                        ExplanationView(explanations: explanations, onEdit: edit, onRemove: note.remove, onOpenLink: openLink)
                            .frame(height: isTrayOpen ? column.size.height * (tray.slides.isEmpty ? 0.7 : 0.5) : nil)
                        Divider()
                        trayBar
                    }
                    if isTrayOpen || explanations.isEmpty {
                        TrayView(tray: tray, prompts: prompts, note: note) { reader.open($0.url, slideNumber: $0.number) }
                    }
                }
            }
            .inspectorColumnWidth(min: 170, ideal: 240, max: 520)
        }
        .navigationTitle(reader.title)
        .navigationSubtitle(subtitle)
        .toolbar { toolbar }
        .searchable(text: $reader.searchText, isPresented: $reader.isSearching, prompt: "Search slides")
        .onSubmit(of: .search) { reader.showNextMatch() }
        // Restarts on every keystroke, so the search runs once typing pauses.
        .task(id: reader.searchText) {
            try? await Task.sleep(for: .milliseconds(300))
            if !Task.isCancelled { reader.search() }
        }
        .onChange(of: reader.isSearching) { _, isSearching in
            if !isSearching { reader.focusPDF() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .PDFViewPageChanged, object: reader.pdfView)) { _ in
            reader.updatePageIndex()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSScrollView.didLiveScrollNotification)) { notification in
            // Other lists scroll too, so check that it was the PDF.
            if let view = notification.object as? NSView, view.isDescendant(of: reader.pdfView) { reader.updatePageIndex() }
        }
        // PDFs opened from Finder or dropped on the Dock icon.
        .onOpenURL { reader.open($0) }
        // Files may have changed while another app was in front.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            folder.refresh()
            tray.refresh()
            prompts.reload()
            note.reloadIfChanged()
            index.update(root: folder.root)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
            note.finish()
            reader.saveHighlights()
            // Quitting is a good moment too. If this fails, the button is
            // still there next time.
            updater?.check()
            if updater?.isReady == true { try? updater?.install() }
        }
        .task {
            while let updater, !Task.isCancelled {
                updater.check()
                try? await Task.sleep(for: .seconds(3))
            }
        }
        .task {
            while let updater, !Task.isCancelled {
                let isDone = await updater.checkOnline()
                try? await Task.sleep(for: .seconds(isDone ? 6 * 60 * 60 : 10 * 60))
            }
        }
        .alert("Updates", isPresented: Binding { updater?.message != nil } set: { if !$0 { updater?.message = nil } }) {
            Button("OK") {}
        } message: {
            Text(updater?.message ?? "")
        }
        // The tray draws slides from the file, so highlights appear once saved.
        .onChange(of: reader.saveCount) { tray.refresh() }
        .onChange(of: tray.slides.count) { old, new in if new > old { isTrayShown = true } }
        // Make room for an explanation. This ends only when the column closes:
        // zooming at every slide without one would make the slides jump.
        .onChange(of: isTrayShown && !explanations.isEmpty, initial: true) { _, isShown in
            if isShown { reader.keepSlideVisible() }
        }
        .onChange(of: isTrayShown) { _, isShown in
            if !isShown { reader.stopKeepingSlideVisible() }
        }
        .environment(practice)
        .environment(tray)
        .onChange(of: index.version, initial: true) {
            practice.readNotes(index.files.values)
            readCardsInNote()
        }
        .onChange(of: note.text) { readCardsInNote() }
        .onChange(of: practice.isPracticing) { _, isPracticing in
            guard isPracticing else { return }
            reader.rememberPlace()
            // Typing must not go into a text field during practice.
            reader.focusPDF()
        }
        .sheet(isPresented: isChoosingExam) {
            if let examFolder = practice.examFolder { ExamDateView(practice: practice, folder: examFolder) }
        }
        .sheet(item: $prompts.editing) { PromptsEditor(store: prompts, edit: $0) }
        .alert("Prompts", isPresented: hasPromptsError) {
            Button("OK") {}
        } message: {
            Text(prompts.errorMessage ?? "")
        }
        .alert("Practice", isPresented: hasPracticeError) {
            Button("OK") {}
        } message: {
            Text(practice.errorMessage ?? "")
        }
        // Here and not in the tray, which may be closed while copying from the menu.
        .alert("Tray", isPresented: hasTrayError) {
            Button("OK") {}
        } message: {
            Text(tray.errorMessage ?? "")
        }
        .onChange(of: folder.root, initial: true) { index.update(root: folder.root) }
        .onChange(of: index.focusRequests) {
            columns = .all
            sidebarTab = .search
        }
        .onChange(of: reader.document?.documentURL, initial: true) { showNote() }
        .dropDestination(for: URL.self) { urls, _ in
            guard let url = urls.first(where: { $0.pathExtension.lowercased() == "pdf" }) else { return false }
            reader.open(url)
            return true
        }
        .onAppear {
            keys.start(for: reader.pdfView, onKey: handle)
            dividers.start(for: reader.pdfView)
        }
        .alert("Something went wrong", isPresented: hasError) {
            Button("OK") {}
        } message: {
            Text(reader.errorMessage ?? "")
        }
        .alert(reader.slidePrompt == .goTo ? "Go to Slide" : "Add Slides to Tray",
               isPresented: isPrompting, presenting: reader.slidePrompt) { prompt in
            TextField(prompt == .goTo ? "14" : "12-18, 20", text: $slideNumbers)
            Button(prompt == .goTo ? "Go" : "Add") { finish(prompt) }
            Button("Cancel", role: .cancel) {}
        } message: { prompt in
            Text(prompt == .goTo ? "Type a slide number." : "Type slide numbers, such as 12-18, 20.")
        }
        // The notes panel shows these messages, so it must not stay hidden.
        .onChange(of: note.hasConflict || note.errorMessage != nil) { _, needsPanel in
            if needsPanel { isNoteShown = true }
        }
        .alert(folder.renaming?.isFolder == true ? "Rename Folder" : "Rename PDF",
               isPresented: isRenaming, presenting: folder.renaming) { item in
            TextField("Name", text: $newName)
            Button("Rename") { rename(item, to: newName) }
            Button("Cancel", role: .cancel) {}
        } message: { item in
            Text(item.isFolder
                ? "This renames the folder on your Mac. Links to its slides in your notes change too."
                : "This renames the file on your Mac, and its note if it has one. Links to its slides in your notes change too.")
        }
        .onChange(of: folder.renaming?.id) {
            if let item = folder.renaming { newName = item.name }
        }
        .onChange(of: note.pasting) { _, pasting in
            guard pasting != nil else { return }
            if note.exists {
                paste()
            } else if note.earlierNote != nil {
                note.pasting = nil
                isNoteShown = true
                reader.errorMessage = "This PDF was renamed or moved. Choose under the slides which note to use, then paste again."
            }
        }
        .alert("Start a note for this PDF?", isPresented: isAskingToStartNote) {
            Button("Start a Note and Paste") {
                note.start()
                if note.exists { paste() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This creates “\(note.url?.lastPathComponent ?? "")” next to the PDF and adds the text you copied from your AI chat to it.")
        }
        .onChange(of: reader.slidePrompt) { _, prompt in
            if prompt != nil { slideNumbers = "" }
        }
        .frame(minWidth: 900, minHeight: 560)
    }

    /// Handles a key pressed while reading. Returns whether it did something.
    private func handle(_ key: KeyListener.Key, isRepeat: Bool) -> Bool {
        if practice.isPracticing { return handleInPractice(key) }
        // Holding an arrow key keeps moving; other keys act only once.
        switch key {
        case .left: reader.showPreviousSlide()
        case .right: reader.showNextSlide()
        case .character("s"): if !isRepeat { addCurrentSlide() }
        case .character("x"): if !isRepeat { snip() }
        case .escape:
            guard reader.isSnipping else { return false }
            reader.cancelSnip()
        case .character("e"): if !isRepeat { note.pasting = .explanation }
        case .character("h"): if !isRepeat { reader.toggleHighlight() }
        case .character(let text):
            guard let color = HighlightColor.allCases.first(where: { $0.key == text }) else { return false }
            if !isRepeat { reader.toggleHighlight(in: color) }
        default: return false
        }
        return true
    }

    // MARK: Practice

    private func handleInPractice(_ key: KeyListener.Key) -> Bool {
        switch key {
        case .escape: stopPracticing()
        case .space: if practice.card != nil { revealAnswer() }
        case .character(let text): if let grade = Int(text).flatMap(Grade.init) { practice.grade(grade) }
        // The slides around the answer may help, so allow turning pages then.
        case .left: if practice.isRevealed { reader.showPreviousSlide() }
        case .right: if practice.isRevealed { reader.showNextSlide() }
        }
        return true
    }

    private func revealAnswer() {
        practice.reveal()
        guard let card = practice.card, let pdf = card.pdf, let url = reader.memory.locate(pdf.path) else { return }
        reader.show(url, slideNumber: card.slideNumber)
    }

    private func stopPracticing() {
        practice.stop()
        reader.goBack()
    }

    /// The note may be newer than the index, which reads only saved files.
    private func readCardsInNote() {
        if let url = note.url, note.exists { practice.readNote(note.text, at: url) }
    }

    /// Hides the slide until the answer is shown, because it could give it away.
    @ViewBuilder private var practiceCover: some View {
        let hasSlide = practice.card?.pdf != nil
        if !practice.isRevealed || !hasSlide {
            Rectangle().fill(.background).overlay {
                if practice.card != nil {
                    Text(practice.isRevealed ? "This card has no slide link." : "Answer in your head first.")
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var isChoosingExam: Binding<Bool> {
        Binding { practice.examFolder != nil } set: { if !$0 { practice.examFolder = nil } }
    }

    private var hasPracticeError: Binding<Bool> {
        Binding { practice.errorMessage != nil } set: { if !$0 { practice.errorMessage = nil } }
    }

    private var hasPromptsError: Binding<Bool> {
        Binding { prompts.errorMessage != nil } set: { if !$0 { prompts.errorMessage = nil } }
    }

    private var hasTrayError: Binding<Bool> {
        Binding { tray.errorMessage != nil } set: { if !$0 { tray.errorMessage = nil } }
    }

    /// Opens and closes the tray below an explanation. The number shows that S
    /// still adds slides while the tray is closed.
    private var trayBar: some View {
        Button { isTrayOpen.toggle() } label: {
            HStack {
                Text(tray.slides.isEmpty ? "Tray" : "Tray (\(tray.slides.count))").font(.headline)
                Spacer()
                Image(systemName: isTrayOpen ? "chevron.down" : "chevron.up").foregroundStyle(.secondary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            // Makes the empty part between them clickable too.
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .help(isTrayOpen ? "Close the tray, to give the explanation more room" : "Open the tray")
    }

    /// Adds text to the end of the note and shows it.
    private func addToNote(_ text: String) {
        isNoteShown = true
        note.append(text)
    }

    // MARK: Explanations

    /// What the AI said about the slide on screen. During practice it could
    /// give the answer away, so it waits until the answer is shown.
    private var explanations: [Explanation] {
        practice.isPracticing && !practice.isRevealed ? [] : note.explanations(ofSlide: reader.pageIndex + 1)
    }

    private func edit(_ explanation: Explanation) {
        isNoteShown = true
        note.isEditingFoundText = true
        note.pendingSearch = note.text.components(separatedBy: "\n")[explanation.lines.lowerBound]
    }

    private func openLink(_ address: String) {
        if let folder = note.folder, let target = SlideLink.target(of: address, noteFolder: folder) {
            if let pdf = reader.memory.locate(target.pdf.path) {
                reader.openLink(pdf, slideNumber: target.slideNumber)
            } else {
                reader.errorMessage = "“\(target.pdf.lastPathComponent)” could not be found."
            }
        } else if let url = URL(string: address), ["http", "https"].contains(url.scheme?.lowercased()) {
            NSWorkspace.shared.open(url)
        }
    }

    /// Adds a part of a slide to the tray.
    private func snip() {
        reader.snip { slide in
            guard let document = reader.document else { return }
            tray.add([slide], from: document)
        }
    }

    private func addCurrentSlide() {
        guard let document = reader.document, let slide = reader.currentSlide else { return }
        tray.add([slide], from: document)
    }

    /// Switches to the note of the open PDF.
    private func showNote() {
        let url = reader.document?.documentURL
        note.show(for: url, formerPaths: url.map(reader.memory.formerPaths) ?? [])
    }

    /// Opens a result of searching all lectures.
    private func open(_ result: SearchResult) {
        let url = URL(filePath: result.path)
        if let number = result.slideNumber {
            reader.open(url, slideNumber: number)
            reader.mark(index.answeredQuery)
            return
        }
        let pdf = url.deletingPathExtension().appendingPathExtension("pdf")
        if FileManager.default.fileExists(atPath: pdf.path) {
            reader.open(pdf)
            isNoteShown = true
            showNote()
            note.pendingSearch = result.line
        } else {
            // A Markdown file that doesn't belong to a PDF.
            NSWorkspace.shared.open(url)
        }
    }

    /// Answers the dialog that asks for slide numbers.
    private func finish(_ prompt: SlidePrompt) {
        guard let document = reader.document,
              let numbers = Slide.numbers(in: slideNumbers, slideCount: document.pageCount)
        else {
            reader.errorMessage = "Type slide numbers from 1 to \(reader.document?.pageCount ?? 1), such as 14 or 12-18."
            return
        }
        switch prompt {
        case .goTo:
            reader.goToSlide(numbers[0])
        case .addToTray:
            tray.add(numbers.compactMap { reader.slide(at: $0 - 1) }, from: document)
        }
    }

    private var isCurrentSlideInTray: Bool {
        guard let id = reader.currentSlide?.id else { return false }
        return tray.contains(id)
    }

    /// Appears after a click on a slide link.
    private func returnButton(to start: ReaderModel.Place) -> some View {
        let isSamePDF = start.url.path == reader.document?.documentURL?.path
        let name = isSamePDF ? "" : start.url.deletingPathExtension().lastPathComponent + ", "
        return HStack(spacing: 10) {
            Button("Back to \(name)slide \(start.pageIndex + 1)", systemImage: "arrow.uturn.backward") { reader.returnToLink() }
            Button("Hide", systemImage: "xmark") { reader.forgetLink() }
                .labelStyle(.iconOnly)
                .foregroundStyle(.secondary)
        }
        .buttonStyle(.plain)
        .lineLimit(1)
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(.regularMaterial, in: .capsule)
        .shadow(radius: 3)
        .padding(12)
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label("No PDF open", systemImage: "doc.richtext")
        } description: {
            Text("Drag a PDF here, or open one.")
        } actions: {
            Button("Open PDF…") { reader.showOpenPanel() }
        }
    }

    private var subtitle: String {
        guard let document = reader.document else { return "" }
        let page = "Slide \(reader.pageIndex + 1) of \(document.pageCount)"
        if reader.hasNoMatches { return page + ", no matches" }
        guard !reader.matches.isEmpty else { return page }
        return page + ", match \(reader.matchIndex + 1) of \(reader.matches.count)"
    }

    /// Asks before pasting if there is no note yet, because Folio makes one
    /// only when told to.
    private var isAskingToStartNote: Binding<Bool> {
        Binding { note.pasting != nil && !note.exists && note.earlierNote == nil } set: { if !$0 { note.pasting = nil } }
    }

    private func paste() {
        let pasting = note.pasting
        note.pasting = nil
        guard let folder = note.folder, let current = reader.document?.documentURL else { return }
        // Copied slides are files, and a file can also come with its name as text.
        guard pasteboard.types?.contains(.fileURL) != true,
              let answer = pasteboard.string(forType: .string), !answer.allSatisfy(\.isWhitespace) else {
            reader.errorMessage = "Copy the answer from your AI chat first. There is no text from it on the clipboard."
            return
        }
        let others = index.files.values.filter { !$0.isNote }.map { URL(filePath: $0.path) }
        let pdfs = [current] + tray.slides.map(\.url) + others.sorted { $0.path < $1.path }
        if pasting == .explanation {
            let parts = Explanation.parts(of: answer, currentSlide: reader.pageIndex + 1, slideCount: reader.document?.pageCount ?? 1)
            for part in parts {
                note.addExplanation(Explanation.markdown(part.text, slideNumber: part.slideNumber, pdf: current, pdfs: pdfs, noteFolder: folder))
            }
            // Show where it went, if that isn't the slide on screen.
            if !parts.contains(where: { $0.slideNumber == reader.pageIndex + 1 }) { reader.goToSlide(parts[0].slideNumber) }
            // The note's panel asks what to do if another app changed the file.
            if note.hasConflict || note.errorMessage != nil { isNoteShown = true } else { isTrayShown = true }
        } else {
            addToNote(AIAnswer.markdown(answer, current: current, pdfs: pdfs, noteFolder: folder))
        }
    }

    private var isRenaming: Binding<Bool> {
        Binding { folder.renaming != nil } set: { if !$0 { folder.renaming = nil } }
    }

    private func rename(_ item: FolderItem, to name: String) {
        // Anything unsaved would be written under the old name later.
        guard saveEverything() else {
            reader.errorMessage = reader.errorMessage ?? "Nothing was renamed, because your note could not be saved first."
            return
        }
        // The PDF may be outside the lectures folder.
        let notes = folder.notes + [note.url, item.isFolder ? nil : NoteModel.noteURL(for: item.url)].compactMap { $0 }
        do {
            guard let rename = try Rename.perform(item, to: name, notes: notes) else { return }
            reader.didRename(rename)
            tray.didRename(rename)
            practice.didRename(rename)
            folder.didRename(rename)
            index.didRename(rename)
            showNote()
            // The open note may belong to another PDF and link to this one.
            note.reloadIfChanged()
            if !rename.failedNotes.isEmpty {
                reader.errorMessage = "It was renamed, but the links in these notes could not be updated: \(rename.failedNotes.joined(separator: ", "))"
            }
        } catch {
            reader.errorMessage = "Nothing was renamed. \(error.localizedDescription)"
        }
    }

    /// Returns false if something could not be saved, and shows the note if it
    /// was that.
    private func saveEverything() -> Bool {
        reader.saveHighlights()
        note.save()
        if !note.isSaved { isNoteShown = true }
        return !reader.hasUnsavedHighlights && note.isSaved
    }

    /// Only its buttons close it. macOS would also close it when another app
    /// comes to the front, before anybody has read it.
    /// Not during practice: it would be in the way, and the button is off then.
    private var isShowingNews: Binding<Bool> {
        Binding { updater?.isNews == true && !practice.isPracticing } set: { _ in }
    }

    /// Points at the Update button.
    private var updateNews: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(updater?.newsTitle ?? "").font(.headline)
            Text("Click **Update** to switch to it. It takes a few seconds, saves your work and returns to this slide.")
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button("Later") { updater?.didSeeNews() }
                Button("Update") {
                    updater?.didSeeNews()
                    installUpdate()
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(16)
        .frame(width: 300)
        .interactiveDismissDisabled()
    }

    private func installUpdate() {
        guard saveEverything() else {
            reader.errorMessage = reader.errorMessage ?? "Folio was not updated, because your note could not be saved first."
            return
        }
        do {
            try updater?.install()
            try updater?.reopen()
        } catch {
            reader.errorMessage = "Folio could not be updated. \(error.localizedDescription)"
        }
    }

    private var isPrompting: Binding<Bool> {
        Binding { reader.slidePrompt != nil } set: { isShown in
            if !isShown { reader.slidePrompt = nil }
        }
    }

    private var hasError: Binding<Bool> {
        Binding { reader.errorMessage != nil } set: { if !$0 { reader.errorMessage = nil } }
    }

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        ToolbarItemGroup(placement: .navigation) {
            Button("Back", systemImage: "chevron.backward") { reader.goBack() }
                .disabled(!reader.canGoBack)
                .help("Back to where you were before the last jump (⌘[)")
            Button("Forward", systemImage: "chevron.forward") { reader.goForward() }
                .disabled(!reader.canGoForward)
        }
        if updater?.isReady == true {
            ToolbarItem(placement: .navigation) {
                Button("Update", systemImage: "arrow.down.circle") { installUpdate() }
                    .labelStyle(.titleAndIcon)
                    .buttonStyle(.borderedProminent)
                    .disabled(practice.isPracticing)
                    .help("A new version of Folio is ready. This saves your work, and opens Folio again at this slide.")
                    .popover(isPresented: isShowingNews, arrowEdge: .bottom) { updateNews }
            }
        }
        ToolbarItemGroup {
            // Clicking highlights in the last color; holding or clicking the
            // arrow offers the others.
            Menu {
                ForEach(HighlightColor.allCases) { color in
                    Button("\(color.name) (\(color.key))") { reader.toggleHighlight(in: color) }
                }
            } label: {
                Label("Highlight", systemImage: "highlighter")
                    .foregroundStyle(Color(nsColor: reader.highlightColor.color))
            } primaryAction: {
                reader.toggleHighlight()
            }
            .disabled(reader.document == nil)
            .help("Highlight the selected text, or remove its highlight (H)")
            Button(action: addCurrentSlide) {
                Label(isCurrentSlideInTray ? "In Tray" : "Add Slide",
                      systemImage: isCurrentSlideInTray ? "checkmark" : "plus")
                    .labelStyle(.titleAndIcon)
            }
            .disabled(reader.document == nil || isCurrentSlideInTray)
            .help("Add the current slide to the tray (S)")

            Button("Snip", systemImage: "scissors") { snip() }
                .disabled(reader.document == nil)
                .help("Drag a box around part of a slide to add only that to the tray (X)")
            let dueCount = practice.dueCards().count
            Menu {
                Button("This Lecture (\(note.url.map { practice.dueCards(in: $0).count } ?? 0) due)") { practice.start(note: note.url) }
                    .disabled(note.url == nil)
                Button("All Lectures (\(dueCount) due)") { practice.start(note: nil) }
            } label: {
                Label("Practice", systemImage: dueCount > 0 ? "graduationcap.fill" : "graduationcap")
            }
            .help(dueCount > 0 ? "Practice: \(dueCount) cards due" : "Practice with cards from your notes")
            Button("Show or Hide Notes", systemImage: "square.and.pencil") { isNoteShown.toggle() }
                .help("Show or hide the note for this PDF")
            Button("Show or Hide Tray", systemImage: "sidebar.trailing") { isTrayShown.toggle() }
        }
        // Last, because a small window hides the last buttons first, and zooming
        // also works with a trackpad.
        ToolbarItemGroup {
            Button("Zoom Out", systemImage: "minus.magnifyingglass") { reader.zoomOut() }
            Button("Zoom In", systemImage: "plus.magnifyingglass") { reader.zoomIn() }
        }
    }
}
