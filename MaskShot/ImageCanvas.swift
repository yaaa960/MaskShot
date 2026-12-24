import SwiftUI

struct ImageCanvas: View {
    let model: EditorModel
    let source: Source
    private enum DragMode {
        case draw
        case move(Region)
        case resize(Region, CGPoint)
    }
    @State private var mode: DragMode?
    @State private var draft: CGRect?
    @State private var pinch: CGFloat?

    var body: some View {
        GeometryReader { viewport in
            let size = source.size
            let fit = max(
                0.001, min((viewport.size.width - 48) / size.width, (viewport.size.height - 48) / size.height))
            let scale = fit * model.zoom
            ScrollViewReader { scroll in
                ScrollView([.vertical, .horizontal]) {
                    ZStack(alignment: .topLeading) {
                        Image(decorative: source.image, scale: 1).resizable().interpolation(.high)
                            .frame(width: size.width * scale, height: size.height * scale)
                            .background(.white).shadow(color: .black.opacity(0.14), radius: 8, y: 3)
                        ForEach(model.regions) { item in
                            let selected = item.id == model.selection
                            let rect = (selected ? draft : nil) ?? item.rect
                            mark(rect: rect, enabled: item.enabled, selected: selected, scale: scale)
                                .id(item.id)
                        }
                        if case .draw = mode, let draft {
                            mark(rect: draft, enabled: true, selected: true, scale: scale)
                        }
                    }
                    .frame(width: size.width * scale, height: size.height * scale, alignment: .topLeading)
                    .contentShape(Rectangle())
                    .overlay {
                        PointerSurface(crosshair: model.drawing) { origin, point, finished in
                            drag(from: origin, to: point, scale: scale, finished: finished)
                        }
                        .allowsHitTesting(model.editable)
                    }
                    .padding(24)
                    .frame(minWidth: viewport.size.width, minHeight: viewport.size.height)
                }
                .onChange(of: model.reveal) { _, id in
                    if let id {
                        scroll.scrollTo(id, anchor: .center)
                        model.reveal = nil
                    }
                }
                .simultaneousGesture(
                    MagnifyGesture().onChanged { event in
                        if pinch == nil { pinch = model.zoom }
                        model.zoom = min(16, max(0.25, (pinch ?? 1) * event.magnification))
                    }.onEnded { _ in pinch = nil })
            }
        }
        .background(Color.workspace)
        .onChange(of: model.preview) { _, _ in
            mode = nil
            draft = nil
        }
        .onExitCommand {
            model.selection = nil
            model.drawing = false
            model.preview = false
            draft = nil
            mode = nil
        }
    }

    private func mark(rect: CGRect, enabled: Bool, selected: Bool, scale: CGFloat) -> some View {
        let r = (model.preview ? rect.integral : rect).applying(.init(scaleX: scale, y: scale))
        return ZStack {
            if model.preview {
                Rectangle().fill(enabled ? .black : .clear)
            } else {
                Rectangle().fill(enabled ? Color.red.opacity(0.32) : Color.gray.opacity(0.08))
                    .overlay(
                        Rectangle().strokeBorder(
                            enabled ? Color.red : Color.gray,
                            style: StrokeStyle(lineWidth: 1.5, dash: enabled ? [] : [5, 3])))
                if selected {
                    Rectangle().stroke(Color.white, lineWidth: 4)
                    Rectangle().stroke(Color.ocean, lineWidth: 2)
                    ForEach(0..<4, id: \.self) { i in
                        Circle().fill(.white).overlay(Circle().stroke(Color.ocean, lineWidth: 2))
                            .frame(width: 9, height: 9)
                            .position(x: i % 2 == 0 ? 0 : r.width, y: i < 2 ? 0 : r.height)
                    }
                }
            }
        }
        .frame(width: r.width, height: r.height)
        .offset(x: r.minX, y: r.minY)
        .allowsHitTesting(false)
    }

    private func drag(from origin: CGPoint, to point: CGPoint, scale: CGFloat, finished: Bool) {
        defer {
            if finished {
                mode = nil
                draft = nil
            }
        }
        guard model.editable else { return }
        let a = Geometry.point(origin, scale: scale, size: source.size)
        let b = Geometry.point(point, scale: scale, size: source.size)
        if mode == nil { mode = start(a, scale: scale) }
        switch mode {
        case .draw: draft = Geometry.between(a, b)
        case .move(let item): draft = Geometry.move(item.rect, from: a, to: b, in: source.size)
        case .resize(_, let anchor): draft = Geometry.between(anchor, b)
        case nil: break
        }
        guard finished, let draft, draft.width >= 1, draft.height >= 1,
            hypot(point.x - origin.x, point.y - origin.y) >= 2
        else { return }
        let result = draft.integral.intersection(CGRect(origin: .zero, size: source.size))
        switch mode {
        case .draw: model.add(result)
        case .move(let item):
            let offset = CGPoint(
                x: (draft.minX - item.rect.minX).rounded(), y: (draft.minY - item.rect.minY).rounded())
            model.change(item.id, rect: Geometry.move(item.rect, from: .zero, to: offset, in: source.size))
        case .resize(let item, _): model.change(item.id, rect: result)
        case nil: break
        }
    }

    private func start(_ point: CGPoint, scale: CGFloat) -> DragMode {
        if !model.drawing {
            if let selected = model.regions.first(where: { $0.id == model.selection }) {
                let r = selected.rect
                for x in [r.minX, r.maxX] {
                    for y in [r.minY, r.maxY] where hypot(x - point.x, y - point.y) * scale < 9 {
                        return .resize(selected, CGPoint(x: r.minX + r.maxX - x, y: r.minY + r.maxY - y))
                    }
                }
                if r.contains(point) { return .move(selected) }
            }
            if let item = model.regions.last(where: { $0.rect.contains(point) }) {
                model.selection = item.id
                return .move(item)
            }
        }
        model.selection = nil
        return .draw
    }
}

// Track the mouse in the same flipped local coordinate space as the image.
// This also accepts the first drag when the window is inactive.
private struct PointerSurface: NSViewRepresentable {
    let crosshair: Bool
    let action: (CGPoint, CGPoint, Bool) -> Void
    func makeNSView(context: Context) -> Surface { Surface() }
    func updateNSView(_ view: Surface, context: Context) {
        view.action = action
        if view.crosshair != crosshair {
            view.crosshair = crosshair
            view.window?.invalidateCursorRects(for: view)
        }
    }
    final class Surface: NSView {
        var action: ((CGPoint, CGPoint, Bool) -> Void)?
        var crosshair = false
        var origin: CGPoint?
        override var isFlipped: Bool { true }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func resetCursorRects() {
            if crosshair { addCursorRect(visibleRect, cursor: .crosshair) }
        }
        override func mouseDown(with event: NSEvent) {
            let p = convert(event.locationInWindow, from: nil)
            origin = p
            action?(p, p, false)
        }
        override func mouseDragged(with event: NSEvent) {
            guard let origin else { return }
            action?(origin, convert(event.locationInWindow, from: nil), false)
        }
        override func mouseUp(with event: NSEvent) {
            guard let origin else { return }
            self.origin = nil
            action?(origin, convert(event.locationInWindow, from: nil), true)
        }
    }
}
