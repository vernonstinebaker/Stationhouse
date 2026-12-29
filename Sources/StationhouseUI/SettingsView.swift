import SwiftUI
import StationhouseKit

/// Settings screen following `llmchat-mac-settings-ui`:
/// - Sidebar + full-bleed header + glass cards
/// - Labeled **Add** button under each list
/// - One shared Add/Edit dialog per entity (Sites, Categories)
/// - Visible **pencil** and **trash** actions on every row
public struct SettingsView: View {
    @Bindable var viewModel: StationhouseViewModel
    @Namespace private var sectionHighlight
    @State private var pendingDeleteSite: Site? = nil
    @State private var pendingDeleteCategory: DeviceCategory? = nil

    public init(viewModel: StationhouseViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        GeometryReader { proxy in
            let isCompact = proxy.size.width < 680
            Group {
                if isCompact {
                    VStack(spacing: 0) {
                        Picker("Section", selection: $viewModel.selectedSettingsSection) {
                            ForEach(SettingsSection.allCases) { sec in
                                Text(sec.title).tag(sec)
                            }
                        }
                        .pickerStyle(.segmented)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        Divider().opacity(0.45)
                        settingsDetailColumn
                    }
                } else {
                    HStack(spacing: 0) {
                        settingsSidebar
                            .frame(width: 205)
                        Divider()
                            .opacity(0.45)
                        settingsDetailColumn
                    }
                }
            }
        }
        .background(StationhousePalette.windowBackground)
        .sheet(isPresented: Binding(
            get: { viewModel.siteEditorDraft != nil },
            set: { if !$0 { viewModel.siteEditorDraft = nil } }
        )) {
            if let draft = viewModel.siteEditorDraft {
                SiteEditorDialog(
                    initialDraft: draft,
                    onSave: { viewModel.saveSiteDraft($0) },
                    onCancel: { viewModel.siteEditorDraft = nil }
                )
            }
        }
        .sheet(isPresented: Binding(
            get: { viewModel.categoryEditorDraft != nil },
            set: { if !$0 { viewModel.categoryEditorDraft = nil } }
        )) {
            if let draft = viewModel.categoryEditorDraft {
                CategoryEditorDialog(
                    initialDraft: draft,
                    onSave: { viewModel.saveCategoryDraft($0) },
                    onCancel: { viewModel.categoryEditorDraft = nil }
                )
            }
        }
        .confirmationDialog(
            "Delete Site?",
            isPresented: Binding(
                get: { pendingDeleteSite != nil },
                set: { if !$0 { pendingDeleteSite = nil } }
            ),
            presenting: pendingDeleteSite
        ) { site in
            Button("Delete \(site.name)", role: .destructive) {
                viewModel.deleteSite(id: site.id)
                pendingDeleteSite = nil
            }
            Button("Cancel", role: .cancel) { pendingDeleteSite = nil }
        } message: { site in
            Text("This removes \(site.name) and its associated devices from Stationhouse.")
        }
        .confirmationDialog(
            "Delete Category?",
            isPresented: Binding(
                get: { pendingDeleteCategory != nil },
                set: { if !$0 { pendingDeleteCategory = nil } }
            ),
            presenting: pendingDeleteCategory
        ) { category in
            Button("Delete \(category.displayName)", role: .destructive) {
                viewModel.deleteCustomCategory(id: category.id)
                pendingDeleteCategory = nil
            }
            Button("Cancel", role: .cancel) { pendingDeleteCategory = nil }
        } message: { category in
            Text("Devices assigned to \(category.displayName) will revert to their automatic category.")
        }
    }

    private var settingsDetailColumn: some View {
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(viewModel.selectedSettingsSection.title)
                        .font(.system(size: 21, weight: .semibold, design: .rounded))
                    Text(viewModel.selectedSettingsSection.subtitle)
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 18)

            Divider()
                .opacity(0.45)

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    switch viewModel.selectedSettingsSection {
                    case .sites: sitesSection
                    case .categories: categoriesSection
                    case .overrides: overridesSection
                    case .controls: controlsSection
                    case .about: aboutSection
                    }
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 20)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var settingsSidebar: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Settings")
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .padding(.horizontal, 12)
                .padding(.top, 18)
                .padding(.bottom, 8)

            ForEach(SettingsSection.allCases) { section in
                let isSelected = viewModel.selectedSettingsSection == section
                Button {
                    withAnimation(.snappy(duration: 0.2)) {
                        viewModel.selectedSettingsSection = section
                    }
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: section.symbolName)
                            .font(.system(size: 13, weight: .medium))
                            .frame(width: 22)
                        Text(section.title)
                            .font(.system(size: 13, weight: isSelected ? .semibold : .regular, design: .rounded))
                        Spacer()
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .foregroundStyle(isSelected ? StationhousePalette.accent : Color.primary)
                    .background {
                        if isSelected {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(StationhousePalette.accent.opacity(0.12))
                                .matchedGeometryEffect(id: "settings-pill", in: sectionHighlight)
                        }
                    }
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 8)
            }
            Spacer()
        }
        .background(Color.primary.opacity(0.02))
    }

    private var sitesSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionMicroLabel("Configured Sites", systemImage: "building.2")

            ForEach(viewModel.sites) { site in
                GlassCard(cornerRadius: 14, padding: 14) {
                    HStack(spacing: 12) {
                        StatusDot(color: StationhousePalette.siteColor(for: site.connectivity), size: 8, glow: site.connectivity == .online)
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(site.name)
                                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                                TagBadge(site.connectivity.rawValue, tint: StationhousePalette.siteColor(for: site.connectivity))
                            }
                            Text(site.collectorEndpoint?.absoluteString ?? "Direct node (no collector)")
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                        Spacer()
                        HStack(spacing: 4) {
                            Button {
                                viewModel.moveSite(id: site.id, offset: -1)
                            } label: {
                                Image(systemName: "chevron.up")
                                    .font(.system(size: 10, weight: .bold))
                                    .frame(width: 24, height: 24)
                                    .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 6))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Move \(site.name) up")

                            Button {
                                viewModel.moveSite(id: site.id, offset: 1)
                            } label: {
                                Image(systemName: "chevron.down")
                                    .font(.system(size: 10, weight: .bold))
                                    .frame(width: 24, height: 24)
                                    .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 6))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Move \(site.name) down")
                        }
                        Button {
                            viewModel.siteEditorDraft = SiteEditorDraft.forEdit(site)
                        } label: {
                            Image(systemName: "pencil")
                                .font(.system(size: 12, weight: .semibold))
                                .frame(width: 28, height: 28)
                                .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Edit \(site.name)")
                        .help("Edit \(site.name)")

                        Button {
                            pendingDeleteSite = site
                        } label: {
                            Image(systemName: "trash")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.red)
                                .frame(width: 28, height: 28)
                                .background(Color.red.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Delete \(site.name)")
                        .help("Delete \(site.name)")
                    }
                }
            }

            // Labeled Add button under the list (llmchat-mac-settings-ui convention)
            Button {
                viewModel.siteEditorDraft = SiteEditorDraft.forAdd()
            } label: {
                Label("Add Site", systemImage: "plus")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .foregroundStyle(.white)
                    .background(StationhousePalette.accent, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .buttonStyle(.plain)
            .padding(.top, 4)
        }
    }

    private var categoriesSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionMicroLabel("Device Categories", systemImage: "folder")

            ForEach(viewModel.classifier.sortedCategories) { category in
                GlassCard(cornerRadius: 14, padding: 14) {
                    HStack(spacing: 12) {
                        Image(systemName: category.symbolName)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(StationhousePalette.accent)
                            .frame(width: 28, height: 28)
                            .background(StationhousePalette.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
                        Text(category.displayName)
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                        if category.isBuiltIn {
                            TagBadge("Built-in", tint: .secondary)
                        } else {
                            TagBadge("Custom", tint: StationhousePalette.accent)
                        }
                        Spacer()
                        HStack(spacing: 4) {
                            Button {
                                viewModel.moveCategory(id: category.id, offset: -1)
                            } label: {
                                Image(systemName: "chevron.up")
                                    .font(.system(size: 10, weight: .bold))
                                    .frame(width: 24, height: 24)
                                    .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 6))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Move \(category.displayName) up")

                            Button {
                                viewModel.moveCategory(id: category.id, offset: 1)
                            } label: {
                                Image(systemName: "chevron.down")
                                    .font(.system(size: 10, weight: .bold))
                                    .frame(width: 24, height: 24)
                                    .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 6))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Move \(category.displayName) down")
                        }
                        Button {
                            viewModel.categoryEditorDraft = CategoryEditorDraft.forEdit(category)
                        } label: {
                            Image(systemName: "pencil")
                                .font(.system(size: 12, weight: .semibold))
                                .frame(width: 28, height: 28)
                                .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Edit \(category.displayName)")

                        Button {
                            pendingDeleteCategory = category
                        } label: {
                            Image(systemName: "trash")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(category.isBuiltIn ? Color.secondary.opacity(0.65) : Color.red)
                                .frame(width: 28, height: 28)
                                .background(category.isBuiltIn ? Color.primary.opacity(0.03) : Color.red.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
                        }
                        .buttonStyle(.plain)
                        .disabled(category.isBuiltIn)
                        .accessibilityLabel("Delete \(category.displayName)")
                    }
                }
            }

            Button {
                viewModel.categoryEditorDraft = CategoryEditorDraft.forAdd()
            } label: {
                Label("Add Category", systemImage: "plus")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .foregroundStyle(.white)
                    .background(StationhousePalette.accent, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .buttonStyle(.plain)
            .padding(.top, 4)
        }
    }

    private var overridesSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionMicroLabel("Manual Category Overrides", systemImage: "arrow.triangle.branch")
            Text("Assigning a category here pins the device permanently until you reset it to Automatic.")
                .font(.caption)
                .foregroundStyle(.secondary)

            ForEach(viewModel.devices) { device in
                GlassCard(cornerRadius: 12, padding: 12) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(device.name)
                                .font(.system(size: 13, weight: .semibold, design: .rounded))
                            Text(viewModel.siteName(for: device.siteID))
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Picker("Category", selection: Binding(
                            get: { device.manualCategoryOverride ?? "__auto__" },
                            set: { selected in
                                viewModel.setManualOverride(deviceID: device.id, categoryID: selected == "__auto__" ? nil : selected)
                            }
                        )) {
                            Text("Automatic").tag("__auto__")
                            ForEach(viewModel.classifier.sortedCategories) { cat in
                                Text(cat.displayName).tag(cat.id)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 150)
                    }
                }
            }
        }
    }

    private var controlsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionMicroLabel("Opt-In Authenticated Controls (Dry-Run)", systemImage: "lock.shield")
            Text("All smart-device controls are disabled by default and isolated from read-only telemetry paths. Actions below run through the dry-run audit executor only.")
                .font(.caption)
                .foregroundStyle(.secondary)

            let controllable = viewModel.devices.filter { $0.capabilities.contains(.controllable) }
            ForEach(controllable) { device in
                GlassCard(cornerRadius: 14, padding: 14) {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(device.name)
                                .font(.system(size: 13, weight: .semibold, design: .rounded))
                            Text(device.control.isEnabled ? "Opted in · Dry-Run Auth Required" : "Disabled (Read-Only Default)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Toggle("Opt-in", isOn: Binding(
                            get: { device.control.isEnabled },
                            set: { _ in viewModel.toggleControlOptIn(deviceID: device.id) }
                        ))
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .tint(StationhousePalette.accent)
                        Button("Dry-Run Toggle") {
                            Task { await viewModel.runDryRunControl(deviceID: device.id, action: .toggle) }
                        }
                        .buttonStyle(.bordered)
                    }
                }
            }

            if !viewModel.controlAuditLog.isEmpty {
                SectionMicroLabel("Audit Log", systemImage: "list.bullet.clipboard")
                ForEach(viewModel.controlAuditLog.reversed()) { entry in
                    GlassCard(cornerRadius: 10, padding: 10) {
                        HStack {
                            StatusPill(
                                entry.outcome == .dryRunExecuted ? "Dry-Run OK" : "Rejected",
                                color: entry.outcome == .dryRunExecuted ? StationhousePalette.statusColor(for: .online) : .red
                            )
                            Text("\(entry.deviceID) · \(entry.action.rawValue)")
                                .font(.system(size: 11, design: .monospaced))
                            Spacer()
                            if let reason = entry.rejectionReason {
                                Text(reason.rawValue)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        }
    }

    private var aboutSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            GlassCard(cornerRadius: 16, padding: 18) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Stationhouse")
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                    Text("Standalone, read-only-first multi-site device dashboard for macOS, iPadOS, and iOS.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Divider()
                    HStack {
                        Text("Version")
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(StationhouseViewModel.appVersionDisplay)
                            .font(.system(size: 12, design: .monospaced))
                    }
                    HStack {
                        Text("License")
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text("MIT")
                    }
                }
            }
        }
    }
}

struct SiteEditorDialog: View {
    @State private var draft: SiteEditorDraft
    let onSave: (SiteEditorDraft) -> Void
    let onCancel: () -> Void

    init(initialDraft: SiteEditorDraft, onSave: @escaping (SiteEditorDraft) -> Void, onCancel: @escaping () -> Void) {
        self._draft = State(initialValue: initialDraft)
        self.onSave = onSave
        self.onCancel = onCancel
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(draft.isEditing ? "Edit Site" : "Add Site")
                .font(.system(size: 18, weight: .bold, design: .rounded))

            VStack(alignment: .leading, spacing: 6) {
                Text("Name").font(.caption).foregroundStyle(.secondary)
                TextField("e.g. Apartment B", text: $draft.name)
                    .textFieldStyle(.roundedBorder)
            }

            HStack {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Kind").font(.caption).foregroundStyle(.secondary)
                    Picker("Kind", selection: $draft.kind) {
                        Text("Home").tag(SiteKind.home)
                        Text("Remote Cloud").tag(SiteKind.remoteCloud)
                        Text("Tailnet").tag(SiteKind.tailnet)
                    }
                    .labelsHidden()
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text("Status").font(.caption).foregroundStyle(.secondary)
                    Picker("Status", selection: $draft.connectivity) {
                        Text("Online").tag(SiteConnectivity.online)
                        Text("Dormant").tag(SiteConnectivity.dormant)
                        Text("Offline").tag(SiteConnectivity.offline)
                    }
                    .labelsHidden()
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Collector URL (optional)").font(.caption).foregroundStyle(.secondary)
                TextField("http://collector.example:7840", text: $draft.collectorURLText)
                    .textFieldStyle(.roundedBorder)
            }

            HStack {
                Spacer()
                Button("Cancel", action: onCancel)
                    .buttonStyle(.bordered)
                Button(draft.isEditing ? "Save Changes" : "Add Site") {
                    onSave(draft)
                }
                .buttonStyle(.borderedProminent)
                .tint(StationhousePalette.accent)
                .disabled(draft.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(20)
        .frame(minWidth: 360, idealWidth: 400)
    }
}

struct CategoryEditorDialog: View {
    @State private var draft: CategoryEditorDraft
    let onSave: (CategoryEditorDraft) -> Void
    let onCancel: () -> Void

    init(initialDraft: CategoryEditorDraft, onSave: @escaping (CategoryEditorDraft) -> Void, onCancel: @escaping () -> Void) {
        self._draft = State(initialValue: initialDraft)
        self.onSave = onSave
        self.onCancel = onCancel
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(draft.isEditing ? "Edit Category" : "Add Category")
                .font(.system(size: 18, weight: .bold, design: .rounded))

            VStack(alignment: .leading, spacing: 6) {
                Text("Name").font(.caption).foregroundStyle(.secondary)
                TextField("e.g. AI Lab", text: $draft.name)
                    .textFieldStyle(.roundedBorder)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("SF Symbol").font(.caption).foregroundStyle(.secondary)
                TextField("square.grid.2x2", text: $draft.symbolName)
                    .textFieldStyle(.roundedBorder)
            }

            HStack {
                Spacer()
                Button("Cancel", action: onCancel)
                    .buttonStyle(.bordered)
                Button(draft.isEditing ? "Save Changes" : "Add Category") {
                    onSave(draft)
                }
                .buttonStyle(.borderedProminent)
                .tint(StationhousePalette.accent)
                .disabled(draft.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(20)
        .frame(minWidth: 340, idealWidth: 380)
    }
}
