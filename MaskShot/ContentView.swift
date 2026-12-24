import SwiftUI

extension Color {
    static let ocean = Color(red: 0.015, green: 0.48, blue: 0.46)
    static let ink = Color(nsColor: .labelColor)
    static let workspace = Color(
        nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
                ? NSColor(white: 0.12, alpha: 1) : NSColor(srgbRed: 0.905, green: 0.923, blue: 0.93, alpha: 1)
        })
}

struct ContentView: View {
    @Bindable var model: EditorModel
    @State private var hovering = false
    var body: some View {
        VStack(spacing: 0) {
            if let source = model.source {
                controls
                Divider()
                HStack(spacing: 0) {
                    ImageCanvas(model: model, source: source).id(source.url)
                    Divider()
                    DetectionList(model: model).frame(width: 260)
                }
                Divider()
                status
            } else {
                welcome
            }
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .tint(.ocean)
        .disabled(model.busy != nil)
        .overlay {
            if let busy = model.busy {
                ZStack {
                    Color.black.opacity(0.12)
                    HStack(spacing: 14) {
                        ProgressView().controlSize(.small)
                        Text(tr(busy)).font(.headline)
                    }
                    .padding(24).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
                }
            }
        }
        .overlay {
            if hovering {
                RoundedRectangle(cornerRadius: 10).strokeBorder(Color.ocean, lineWidth: 3).allowsHitTesting(false)
            }
        }
        .dropDestination(for: URL.self) { urls, _ in
            guard urls.count == 1, let url = urls.first, url.isFileURL, model.busy == nil else { return false }
            model.open(url)
            return true
        } isTargeted: {
            hovering = $0
        }
        .alert(
            tr(model.problem?.rawValue ?? "read"),
            isPresented: Binding(get: { model.problem != nil }, set: { if !$0 { model.problem = nil } })
        ) {
            Button(tr("ok")) { model.problem = nil }
        }
    }

    private var welcome: some View {
        VStack(spacing: 24) {
            VStack(spacing: 6) {
                Text("MaskShot").font(.system(size: 31, weight: .bold, design: .rounded))
                Text(tr("tagline")).foregroundStyle(.secondary).font(.system(size: 14))
            }
            VStack(spacing: 0) {
                WelcomeIllustration().padding(.bottom, 24)
                Text(tr("drag")).font(.system(size: 21, weight: .semibold))
                Text("PNG   ·   JPEG   ·   HEIC").foregroundStyle(.secondary)
                    .font(.system(size: 12, weight: .medium)).padding(.top, 9)
                Button(action: model.choose) {
                    Label(tr("choose"), systemImage: "folder").frame(minWidth: 146, minHeight: 29)
                }
                .buttonStyle(PrimaryAction(height: 42)).padding(.top, 26)
            }
            .frame(maxWidth: 580, minHeight: 336)
            .background(
                hovering ? Color.ocean.opacity(0.12) : Color(nsColor: .controlBackgroundColor).opacity(0.72),
                in: RoundedRectangle(cornerRadius: 24)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 24).strokeBorder(
                    Color.ocean.opacity(hovering ? 1 : 0.48),
                    style: StrokeStyle(lineWidth: 1.8, lineCap: .round, dash: [6, 7])))
            Label(tr("private"), systemImage: "lock.fill").font(.callout).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            RadialGradient(
                colors: [Color.ocean.opacity(0.085), .clear], center: .center, startRadius: 40, endRadius: 540))
    }

    private var controls: some View {
        HStack(spacing: 12) {
            Button {
                model.choose()
            } label: {
                Label(tr("open"), systemImage: "folder")
            }
            Divider().frame(height: 22)
            Button {
                model.drawing.toggle()
                model.selection = nil
            } label: {
                Label(tr("add"), systemImage: "plus.rectangle.dashed")
            }
            .foregroundStyle(model.drawing ? Color.ocean : .ink).disabled(model.preview)
            HStack(spacing: 7) {
                Button {
                    model.magnify(0.8)
                } label: {
                    Image(systemName: "minus.magnifyingglass")
                }.help(tr("zoomOut"))
                Button {
                    model.zoom = 1
                } label: {
                    Text(
                        model.zoom == 1
                            ? tr("fit") : Double(model.zoom).formatted(.percent.precision(.fractionLength(0)))
                    )
                    .font(.caption.monospacedDigit()).frame(minWidth: 48)
                }.help(tr("fit"))
                Button {
                    model.magnify(1.25)
                } label: {
                    Image(systemName: "plus.magnifyingglass")
                }.help(tr("zoomIn"))
            }
            Divider().frame(height: 22)
            Button {
                model.undo()
            } label: {
                Image(systemName: "arrow.uturn.backward")
            }
            .disabled(!model.canUndo || model.preview).help(tr("undo"))
            Button {
                model.redo()
            } label: {
                Image(systemName: "arrow.uturn.forward")
            }
            .disabled(!model.canRedo || model.preview).help(tr("redo"))
            Spacer(minLength: 2)
            Button {
                model.togglePreview()
            } label: {
                Label(tr(model.preview ? "edit" : "preview"), systemImage: model.preview ? "pencil" : "eye")
            }.foregroundStyle(model.preview ? Color.ocean : .ink)
            Button {
                model.copy()
            } label: {
                Label(tr("copyAction"), systemImage: "doc.on.doc")
            }
            Button {
                model.save()
            } label: {
                Label(tr("save"), systemImage: "square.and.arrow.down").padding(.horizontal, 5)
            }.buttonStyle(PrimaryAction(height: 32))
        }
        .buttonStyle(.borderless).foregroundStyle(Color.ink).lineLimit(1).padding(.horizontal, 20).frame(
            height: 56)
    }

    private var status: some View {
        HStack(spacing: 14) {
            Label(
                String(format: tr("total"), model.activeCount, model.regions.count), systemImage: "rectangle.fill"
            )
            .fontWeight(.medium)
            Divider().frame(height: 14)
            Text(tr("review")).foregroundStyle(.secondary)
            Spacer()
            if let notice = model.notice {
                Label(tr(notice), systemImage: "checkmark.circle.fill").foregroundStyle(Color.ocean)
            } else if let source = model.source {
                Text("\(source.image.width) × \(source.image.height) px").monospacedDigit().foregroundStyle(
                    .secondary)
            }
        }.font(.callout).padding(.horizontal, 20).frame(height: 39)
    }
}

private struct WelcomeIllustration: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 11).fill(Color.ocean.opacity(0.25)).rotationEffect(.degrees(-12))
                .offset(x: -11, y: -4)
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 4) {
                    ForEach(0..<3, id: \.self) { _ in
                        Circle().fill(Color.ocean.opacity(0.48)).frame(width: 5, height: 5)
                    }
                }
                Capsule().fill(Color.black).frame(width: 64, height: 9)
                Capsule().fill(Color.ocean.opacity(0.25)).frame(width: 80, height: 6)
                Capsule().fill(Color.black).frame(width: 46, height: 9)
            }.frame(width: 112, height: 82).background(.white, in: RoundedRectangle(cornerRadius: 11))
                .shadow(color: .black.opacity(0.13), radius: 9, y: 5)
            Image(systemName: "checkmark.shield.fill").font(.system(size: 48)).symbolRenderingMode(.palette)
                .foregroundStyle(.white, Color.ocean).offset(x: 47, y: 23)
        }.frame(width: 112, height: 82)
    }
}

private struct PrimaryAction: ButtonStyle {
    let height: CGFloat
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .semibold))
            .padding(.horizontal, 12)
            .frame(height: height)
            .foregroundStyle(.white)
            .background(Color(red: 0, green: 0.43, blue: 0.41), in: Capsule())
            .opacity(configuration.isPressed ? 0.75 : 1)
            .contentShape(Capsule())
    }
}
