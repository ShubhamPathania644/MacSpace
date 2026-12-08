import SwiftUI

struct SettingsPage: View {
    @EnvironmentObject var model: AppModel
    @AppStorage(Prefs.appearance) private var appearance = "system"
    @AppStorage(Prefs.safeFirst) private var safeFirst = true
    @AppStorage(Prefs.showHidden) private var showHidden = false
    @AppStorage(Prefs.removalMethod) private var removalMethod = "smart"
    @AppStorage(Prefs.duplicateMinimumMB) private var duplicateMinimumMB = 1

    var body: some View {
        Page {
            PageHeader(eyebrow: "Preferences · MacSpace", title: "Settings",
                       description: "Adjust the appearance, review preferences and cleanup behavior.")

            VStack(spacing: 16) {
                Card {
                    SectionHeader(title: "Appearance", detail: "Choose the window appearance.")
                    HStack(spacing: 8) {
                        choice("System", "circle.lefthalf.filled", value: "system")
                        choice("Light", "sun.max", value: "light")
                        choice("Dark", "moon", value: "dark")
                    }
                }

                Card {
                    SectionHeader(title: "Review preferences", detail: "How results are listed.")
                    toggle("Prioritize safe suggestions", "Show items marked Safe to Clean first.", isOn: $safeFirst)
                    RowDivider()
                    toggle("Protect system files", "Protected macOS files are always locked from selection.",
                           isOn: .constant(true), disabled: true)
                    RowDivider()
                    toggle("Show hidden items", "Include hidden files and folders in Large Files, Duplicate Finder and Storage Analyzer. Applies to the next scan.",
                           isOn: $showHidden)
                }

                Card {
                    SectionHeader(title: "Cleanup", detail: "What happens when you confirm a review.")
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Default removal method").font(.ui(13, .medium)).foregroundStyle(Theme.foreground)
                            Text("Smart deletes caches and logs right away and moves your own files to the Trash.")
                                .font(.ui(11.5)).foregroundStyle(Theme.mutedForeground)
                        }
                        Spacer()
                        Picker("", selection: $removalMethod) {
                            Text("Smart").tag("smart")
                            Text("Move to Trash").tag("trash")
                            Text("Delete").tag("permanent")
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .frame(width: 300)
                    }
                    .padding(.vertical, 6)
                    RowDivider()
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Duplicate Finder minimum size").font(.ui(13, .medium)).foregroundStyle(Theme.foreground)
                            Text("Smaller files are ignored. Applies to the next scan.").font(.ui(11.5)).foregroundStyle(Theme.mutedForeground)
                        }
                        Spacer()
                        Picker("", selection: $duplicateMinimumMB) {
                            Text("1 MB").tag(1)
                            Text("10 MB").tag(10)
                            Text("100 MB").tag(100)
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .frame(width: 200)
                    }
                    .padding(.vertical, 6)
                }

                Card {
                    SectionHeader(title: "Privacy & access", detail: "Full Disk Access lets MacSpace see the Trash, Safari and other apps' containers.")
                    HStack {
                        Label(model.hasFullDiskAccess ? "Full Disk Access granted" : "Full Disk Access not granted",
                              systemImage: model.hasFullDiskAccess ? "checkmark.shield" : "exclamationmark.shield")
                            .font(.ui(13, .medium))
                            .foregroundStyle(model.hasFullDiskAccess ? Theme.safe : Theme.review)
                        Spacer()
                        Button("Open Privacy Settings") { model.openFullDiskAccessSettings() }.buttonStyle(.outline)
                        Button("Check again") { model.hasFullDiskAccess = Permissions.hasFullDiskAccess() }.buttonStyle(.ghost)
                    }
                }

                Card {
                    SectionHeader(title: "Device", detail: "Read from this Mac.")
                    LazyVGrid(columns: [GridItem(.flexible(), alignment: .leading), GridItem(.flexible(), alignment: .leading)],
                              alignment: .leading, spacing: 16) {
                        fact("Model", "\(model.device.model) · \(model.device.detail)")
                        fact("System", model.device.osVersion)
                        fact("Disk", "\(model.disk.name) · \(formatGB(model.disk.total)) GB SSD")
                        fact("Data source", "Live filesystem · \(model.hasFullDiskAccess ? "Full Disk Access" : "standard access")")
                    }
                }
            }

            InfoBanner(icon: "lock.shield", text: Text("MacSpace only removes items you select and confirm. It never touches protected macOS files, iCloud Drive, Mail, Messages, Photos, Keychains or cookies."))
                .padding(.top, 18)
        }
    }

    private func choice(_ title: String, _ icon: String, value: String) -> some View {
        Button { appearance = value } label: { Label(title, systemImage: icon) }
            .buttonStyle(appearance == value ? DSButtonStyle(kind: .primary) : DSButtonStyle(kind: .outline))
    }

    private func toggle(_ title: String, _ detail: String, isOn: Binding<Bool>, disabled: Bool = false) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.ui(13, .medium)).foregroundStyle(Theme.foreground)
                Text(detail).font(.ui(11.5)).foregroundStyle(Theme.mutedForeground).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 20)
            Toggle("", isOn: isOn).toggleStyle(.switch).labelsHidden().disabled(disabled)
        }
        .padding(.vertical, 8)
    }

    private func fact(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.ui(11.5)).foregroundStyle(Theme.mutedForeground)
            Text(value).font(.ui(13, .medium)).foregroundStyle(Theme.foreground)
        }
    }
}
