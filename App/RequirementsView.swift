import ModManagerCore
import SwiftUI

/// Required dependencies that are missing or disabled, with one-click fixes.
/// Requirements are listed under their Nexus names. IDs that only appear in
/// a mod's files (and match nothing on Nexus) are tucked into their own
/// section, so they don't read like mods that need installing.
struct RequirementsView: View {
    @AppModelEnvironment private var model

    var body: some View {
        let missing = model.missingDependencies
        let outdated = model.outdatedDependencies
        let confirmed = missing.filter(model.isConfirmed)
        let unlisted = missing.filter { !model.isConfirmed($0) }
        Group {
            if missing.isEmpty, outdated.isEmpty {
                ContentUnavailableView(
                    "All Requirements Installed",
                    systemImage: "checkmark.seal",
                    description: Text("Every enabled mod has the framework mods it needs.")
                )
            } else {
                List {
                    if !outdated.isEmpty {
                        Section {
                            ForEach(outdated) { OutdatedRequirementRow(requirement: $0) }
                        } header: {
                            Text("Too old for the mods that need them")
                        }
                    }
                    if !confirmed.isEmpty {
                        Section {
                            ForEach(confirmed) { RequirementRow(dependency: $0) }
                        }
                    }
                    if model.isResolvingRequirements && !unlisted.isEmpty {
                        HStack(spacing: 8) {
                            ProgressView().controlSize(.small)
                            Text("Looking up names on Nexus…").foregroundStyle(.secondary)
                        }
                    } else if !unlisted.isEmpty {
                        Section {
                            DisclosureGroup {
                                ForEach(unlisted) { UnlistedRequirementRow(dependency: $0) }
                            } label: {
                                Text("Not listed on Nexus (\(unlisted.count))")
                            }
                            ListNote(text: Text("These IDs come from the mods' own files but don't match anything on their Nexus pages. Often they're covered by the requirements above under another name; if SMAPI's log still reports them missing, search for them."))
                        }
                    }
                }
            }
        }
        .navigationTitle("Requirements")
        .navigationSubtitle(!missing.isEmpty ? String(localized: "\(missing.count) missing") : (model.isResolvingRequirements ? "" : String(localized: "Nothing missing")))
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    model.installMissingDependencies(confirmed)
                } label: {
                    Label("Install All", systemImage: "square.and.arrow.down.on.square")
                }
                .help("Enable or download every missing requirement")
                .disabled(confirmed.isEmpty)
            }
            ToolbarItem(placement: .primaryAction) {
                PlayToolbarButton()
            }
        }
        .task { await model.resolveMissingDependencies() }
    }
}

private struct RequirementRow: View {
    @AppModelEnvironment private var model
    let dependency: MissingDependency

    var body: some View {
        let record = model.record(forDependency: dependency.uniqueID)
        HStack(alignment: .center, spacing: 10) {
            Image(systemName: dependency.disabledCopy == nil ? "puzzlepiece.extension" : "power")
                .font(.title2)
                .foregroundStyle(dependency.disabledCopy == nil ? .red : .orange)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(record?.name ?? dependency.disabledCopy?.displayName ?? dependency.uniqueID).font(.headline)
                    if let nexusID = record?.nexusID { NexusIDLink(modID: nexusID) }
                }
                Text("Needed by \(model.describeNeeding(dependency.requiredBy))")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .help(model.describeNeedingParts(dependency.requiredBy))
                if dependency.disabledCopy != nil {
                    Text("Installed but disabled").font(.caption).foregroundStyle(.orange)
                }
            }
            Spacer()
            if let disabled = dependency.disabledCopy {
                Button("Enable") { model.setEnabled([disabled.id], true) }
            } else if let nexusID = record?.nexusID {
                HStack {
                    Button("Details…") { model.nexusSheet = NexusSheetRequest(modID: nexusID) }
                    Button("Install") { model.installMissingDependencies([dependency]) }
                        .buttonStyle(.borderedProminent)
                }
            } else if let page = record?.downloadPage {
                DownloadPageButton(page: page, site: record?.downloadSite, controlSize: .regular)
            }
        }
        .padding(.vertical, 4)
        .help(dependency.uniqueID)
    }
}

/// A requirement that's on, but in a version SMAPI refuses.
private struct OutdatedRequirementRow: View {
    @AppModelEnvironment private var model
    let requirement: OutdatedDependency

    var body: some View {
        let mod = requirement.installed
        HStack(spacing: 10) {
            Image(systemName: "arrow.up.circle")
                .font(.title2)
                .foregroundStyle(.orange)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(mod.displayName).font(.headline)
                    if let nexusID = model.nexusID(for: mod) { NexusIDLink(modID: nexusID) }
                }
                Text("Needed by \(model.describeNeeding(requirement.requiredBy))")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .help(model.describeNeedingParts(requirement.requiredBy))
                Text("Needs \(requirement.minimumVersion) or later; you have \(mod.version)")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
            Spacer()
            if model.activity(for: [mod]) != nil {
                ActivityCell(mods: [mod]).frame(width: 180)
            } else if model.nexusID(for: mod) != nil {
                Button("Update") { model.updateRequirement(mod) }
                    .buttonStyle(.borderedProminent)
            }
        }
        .padding(.vertical, 4)
        .help(mod.uniqueID)
    }
}

/// An ID from a mod's files that matched nothing on Nexus.
private struct UnlistedRequirementRow: View {
    @AppModelEnvironment private var model
    let dependency: MissingDependency

    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text(dependency.uniqueID).font(.callout.monospaced())
                Text("Needed by \(model.describeNeeding(dependency.requiredBy))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .help(model.describeNeedingParts(dependency.requiredBy))
            }
            Spacer()
            Button("Search Nexus") {
                let query = dependency.uniqueID.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
                model.openInBrowser(URL(string: "https://www.nexusmods.com/games/stardewvalley/mods?keyword=\(query)")!)
            }
            .controlSize(.small)
        }
    }
}
