import SwiftUI

struct SidebarView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        List(selection: $model.selection) {
            ForEach(SidebarItem.mainSections) { item in
                Label {
                    Text(item.title)
                } icon: {
                    Image(systemName: item.symbol).foregroundStyle(model.accentColor)
                }
                .tag(item)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: DS.Spacing.xxs) {
                SidebarFooterButton(item: .profile)
                SidebarFooterButton(item: .settings)
            }
            .padding(.horizontal, DS.Spacing.s + 2)
            .padding(.bottom, DS.Spacing.m)
        }
        .navigationSplitViewColumnWidth(min: 200, ideal: 220, max: 300)
    }
}

/// Profile and Settings sit at the bottom of the sidebar (SPEC §5).
/// Styled to line up with the native sidebar rows above them.
private struct SidebarFooterButton: View {
    var item: SidebarItem
    @Environment(AppModel.self) private var model
    @State private var isHovered = false

    var body: some View {
        let isSelected = model.selection == item
        Button {
            model.selection = item
        } label: {
            HStack(spacing: 6) {
                Image(systemName: item.symbol)
                    .imageScale(.large)
                    .foregroundStyle(model.accentColor)
                    .frame(width: 24)
                Text(item.title).lineLimit(1)
                Spacer(minLength: 0)
                // A stopped sync must not stay unnoticed until somebody looks into the settings.
                if item == .settings, model.phone.status.needsOwner {
                    Image(systemName: "exclamationmark.circle.fill")
                        .foregroundStyle(DS.Palette.danger)
                        .padding(.trailing, DS.Spacing.s)
                        .accessibilityLabel(Text("sync.attention"))
                        .help(Text("sync.attention"))
                }
            }
            .padding(.leading, DS.Spacing.s)
            .padding(.vertical, DS.Spacing.s)
            .contentShape(.rect)
            .background(
                isSelected ? DS.Surface.selected : (isHovered ? DS.Surface.hover : .clear),
                in: .rect(cornerRadius: DS.Radius.m))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("sidebar.\(item.rawValue)")
        .onHover { isHovered = $0 }
        .animation(DS.Motion.quick, value: isHovered)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
