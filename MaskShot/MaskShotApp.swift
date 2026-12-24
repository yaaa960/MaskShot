import SwiftUI

@main
struct MaskShotApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    var body: some Scene {
        Window("MaskShot", id: "editor") {
            ContentView(model: delegate.model)
                .frame(minWidth: 900, minHeight: 600)
                .background(WindowHook())
        }
        .defaultSize(width: 1110, height: 730)
        .windowResizability(.contentMinSize)
        .windowStyle(.hiddenTitleBar)
        .commands { EditorCommands(model: delegate.model) }
    }
}

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = EditorModel()
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if model.busy == "saving" { return .terminateCancel }
        return model.confirmDiscard() ? .terminateNow : .terminateCancel
    }
}

// Keep SwiftUI's window delegate and intercept the close action to check for unsaved edits.
private struct WindowHook: NSViewRepresentable {
    func makeNSView(context: Context) -> HookView { HookView() }
    func updateNSView(_ nsView: HookView, context: Context) {}
    final class HookView: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard let window else { return }
            window.isRestorable = false
            let close = window.standardWindowButton(.closeButton)
            close?.target = self
            close?.action = #selector(requestClose)
        }
        @objc private func requestClose() {
            NSApp.terminate(nil)
        }
    }
}

@MainActor struct EditorCommands: Commands {
    let model: EditorModel
    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button(tr("open")) { model.choose() }.keyboardShortcut("o").disabled(model.busy != nil)
            Button(tr("close")) { NSApp.terminate(nil) }.keyboardShortcut("w")
        }
        CommandGroup(replacing: .saveItem) {
            Button(tr("save")) { model.save() }.keyboardShortcut("s")
                .disabled(model.source == nil || model.busy != nil)
        }
        CommandGroup(replacing: .pasteboard) {
            Button(tr("copyAction")) { model.copy() }.keyboardShortcut("c")
                .disabled(model.source == nil || model.busy != nil)
            Button(tr("delete")) { model.deleteSelection() }.keyboardShortcut(.delete, modifiers: [])
                .disabled(!model.editable || model.selection == nil)
        }
        CommandGroup(replacing: .undoRedo) {
            Button(tr("undo")) { model.undo() }.keyboardShortcut("z").disabled(!model.editable || !model.canUndo)
            Button(tr("redo")) { model.redo() }.keyboardShortcut("z", modifiers: [.shift, .command])
                .disabled(!model.editable || !model.canRedo)
        }
        CommandGroup(after: .toolbar) {
            Button(tr("zoomIn")) { model.magnify(1.25) }.keyboardShortcut("+")
            Button(tr("zoomOut")) { model.magnify(0.8) }.keyboardShortcut("-")
            Button(tr("fit")) { model.zoom = 1 }.keyboardShortcut("0")
            Button(tr("preview")) { model.togglePreview() }.keyboardShortcut("p")
                .disabled(model.source == nil || model.busy != nil)
        }
    }
}
