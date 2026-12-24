import SwiftUI

struct DetectionList: View {
    let model: EditorModel
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(tr("results")).font(.title3.bold())
                Spacer()
                Text("\(model.regions.count)").font(.callout.monospacedDigit().bold())
                    .padding(.horizontal, 9).padding(.vertical, 3).background(.quaternary, in: Capsule())
            }.padding(16)
            Divider()
            ScrollViewReader { reader in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 5) {
                        if model.busy == nil && (model.failed || !model.regions.contains(where: { !$0.manual })) {
                            Label(tr(model.failed ? "analysis" : "none"), systemImage: "exclamationmark.triangle")
                                .font(.callout).foregroundStyle(.secondary).fixedSize(
                                    horizontal: false, vertical: true
                                )
                                .padding(10)
                        }
                        ForEach(model.regions) { item in
                            HStack(spacing: 10) {
                                Button {
                                    model.change(item.id)
                                } label: {
                                    Image(systemName: item.enabled ? "checkmark.square.fill" : "square")
                                        .font(.system(size: 17))
                                        .foregroundStyle(item.enabled ? Color.ocean : .secondary)
                                        .frame(width: 22, height: 24).contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(tr(item.kind.rawValue))
                                .accessibilityAddTraits(item.enabled ? .isSelected : [])
                                .disabled(model.preview)
                                Image(systemName: item.kind.symbol).frame(width: 18).foregroundStyle(.secondary)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(tr(item.kind.rawValue)).fontWeight(.medium)
                                    if !item.hint.isEmpty {
                                        Text(item.hint).font(.system(.caption, design: .monospaced))
                                            .lineLimit(1).truncationMode(.middle).foregroundStyle(.secondary)
                                    }
                                }.opacity(item.enabled ? 1 : 0.55)
                                Spacer(minLength: 0)
                            }
                            .padding(10).frame(minHeight: 48)
                            .background(
                                model.selection == item.id ? Color.ocean.opacity(0.15) : Color.clear,
                                in: RoundedRectangle(cornerRadius: 9)
                            )
                            .contentShape(Rectangle())
                            .onTapGesture {
                                model.selection = item.id
                                model.reveal = item.id
                                model.drawing = false
                            }
                            .id(item.id)
                        }
                    }.padding(8)
                }.onChange(of: model.selection) { _, id in
                    if let id { reader.scrollTo(id) }
                }
            }
            Divider()
            Label(
                tr(model.preview ? "previewHint" : "drawHint"),
                systemImage: model.preview ? "eye" : "cursorarrow.motionlines"
            )
            .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true).padding(16)
        }.background(Color(nsColor: .controlBackgroundColor))
    }
}
