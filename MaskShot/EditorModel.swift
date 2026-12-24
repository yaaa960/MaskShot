import SwiftUI
import UniformTypeIdentifiers

func tr(_ key: String) -> String { NSLocalizedString(key, comment: "") }

@Observable @MainActor
final class EditorModel {
    var source: Source?
    var regions: [Region] = []
    var selection: UUID?
    var drawing = false
    var preview = false
    var zoom: CGFloat = 1
    var busy: String?
    var problem: Problem?
    var failed = false
    var notice: String?
    var reveal: UUID?
    private var saved: [Region] = []
    private var undoStack: [[Region]] = []
    private var redoStack: [[Region]] = []
    private var noticeID = UUID()

    var dirty: Bool { regions != saved }
    var activeCount: Int { regions.filter(\.enabled).count }
    var canUndo: Bool { !undoStack.isEmpty }
    var canRedo: Bool { !redoStack.isEmpty }
    var editable: Bool { source != nil && busy == nil && !preview }

    func confirmDiscard() -> Bool {
        guard dirty else { return true }
        let alert = NSAlert()
        alert.messageText = tr("discardTitle")
        alert.informativeText = tr("discardBody")
        alert.addButton(withTitle: tr("cancel"))
        alert.addButton(withTitle: tr("discard"))
        return alert.runModal() == .alertSecondButtonReturn
    }

    func choose() {
        guard busy == nil else { return }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = ImageLoader.types
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        if panel.runModal() == .OK, let url = panel.url { open(url) }
    }

    func open(_ url: URL) {
        guard busy == nil, confirmDiscard() else { return }
        busy = "loading"
        notice = nil
        Task {
            defer { busy = nil }
            do {
                let loaded = try await Task.detached(priority: .userInitiated) { try ImageLoader.load(url) }.value
                reset(loaded)
                busy = "analyzing"
                do {
                    let image = loaded.image
                    regions = try await Task.detached(priority: .userInitiated) {
                        try TextRecognizer.detect(image)
                    }.value
                    saved = regions
                } catch {
                    failed = true
                }
            } catch {
                problem = error as? Problem ?? .read
            }
        }
    }

    func reset(_ document: Source?) {
        source = document
        regions = []
        saved = []
        selection = nil
        reveal = nil
        undoStack.removeAll()
        redoStack.removeAll()
        failed = false
        drawing = false
        preview = false
        zoom = 1
        notice = nil
    }

    func commit(_ updated: [Region]) {
        guard updated != regions else { return }
        undoStack.append(regions)
        if undoStack.count > 100 { undoStack.removeFirst() }
        redoStack.removeAll()
        regions = updated
        notice = nil
    }

    func undo() {
        guard editable, let previous = undoStack.popLast() else { return }
        redoStack.append(regions)
        regions = previous
        selection = nil
        notice = nil
    }

    func redo() {
        guard editable, let next = redoStack.popLast() else { return }
        undoStack.append(regions)
        regions = next
        selection = nil
        notice = nil
    }

    func change(_ id: UUID, rect: CGRect? = nil) {
        guard editable, let i = regions.firstIndex(where: { $0.id == id }) else { return }
        var next = regions
        if let rect { next[i].rect = rect } else { next[i].enabled.toggle() }
        commit(next)
    }

    func add(_ rect: CGRect) {
        guard editable else { return }
        let region = Region(kind: .manual, rect: rect)
        commit(regions + [region])
        selection = region.id
        drawing = false
    }

    func deleteSelection() {
        guard editable, let i = regions.firstIndex(where: { $0.id == selection }) else { return }
        var next = regions
        if next[i].manual { next.remove(at: i) } else { next[i].enabled = false }
        commit(next)
        selection = nil
    }

    func togglePreview() {
        drawing = false
        preview.toggle()
    }

    func magnify(_ factor: CGFloat) { zoom = min(16, max(0.25, zoom * factor)) }

    private func notify(_ key: String) {
        notice = key
        let token = UUID()
        noticeID = token
        Task {
            try? await Task.sleep(for: .seconds(3))
            if token == noticeID { notice = nil }
        }
    }

    func save() {
        guard let source, busy == nil else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.nameFieldStringValue = source.url.deletingPathExtension().lastPathComponent + "-masked.png"
        panel.canCreateDirectories = true
        panel.isExtensionHidden = false
        let format = FormatPicker(panel)
        panel.accessoryView = format
        let validator = SaveValidator(source)
        panel.delegate = validator
        defer { withExtendedLifetime(validator) {} }
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let jpeg = format.indexOfSelectedItem == 1
        let masks = regions
        busy = "saving"
        Task {
            defer { busy = nil }
            do {
                try await Task.detached(priority: .userInitiated) {
                    try Exporter.write(source, regions: masks, to: url, jpeg: jpeg)
                }.value
                saved = masks
                notify("saved")
            } catch {
                problem = error as? Problem ?? .save
            }
        }
    }

    func copy(to board: NSPasteboard = .general) {
        guard let image = source?.image, busy == nil else { return }
        let masks = regions
        busy = "copying"
        Task {
            defer { busy = nil }
            do {
                let png = try await Task.detached(priority: .userInitiated) {
                    try Exporter.data(image, regions: masks, jpeg: false)
                }.value
                board.prepareForNewContents(with: .currentHostOnly)
                if !board.setData(png, forType: .png) { throw Problem.copy }
                notify("copied")
            } catch { problem = .copy }
        }
    }
}

@MainActor
private final class FormatPicker: NSPopUpButton {
    weak var panel: NSSavePanel?
    init(_ panel: NSSavePanel) {
        self.panel = panel
        super.init(frame: NSRect(x: 0, y: 0, width: 180, height: 30), pullsDown: false)
        addItems(withTitles: ["PNG", "JPEG"])
        target = self
        action = #selector(updateFormat)
        setAccessibilityLabel(tr("fileFormat"))
    }
    required init?(coder: NSCoder) { nil }
    @objc private func updateFormat() {
        guard let panel else { return }
        let base = (panel.nameFieldStringValue as NSString).deletingPathExtension
        panel.allowedContentTypes = indexOfSelectedItem == 1 ? [.jpeg] : [.png]
        panel.nameFieldStringValue = base + (indexOfSelectedItem == 1 ? ".jpg" : ".png")
    }
}

@MainActor
private final class SaveValidator: NSObject, NSOpenSavePanelDelegate {
    let source: Source
    init(_ source: Source) { self.source = source }
    func panel(_ sender: Any, validate url: URL) throws {
        do {
            try source.checkDestination(url)
        } catch {
            throw NSError(domain: "MaskShot", code: 1, userInfo: [NSLocalizedDescriptionKey: tr("original")])
        }
    }
}
