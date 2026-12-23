import SwiftUI
import WorkspaceCore

struct WorkspacesRootView: View {
    @ObservedObject var store: WorkspacesStore

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Sub-tabs
            Picker("", selection: $store.selectedTab) {
                ForEach(WorkspacesStore.WSTab.allCases) { tab in
                    Text(tab.rawValue).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            // Only the tab that owns the message renders it. Without this the same
            // "created!" string appears on Workspaces, New and Doctor at once.
            if store.statusOwner == store.selectedTab {
                if let err = store.statusError {
                    Text(err)
                        .font(.caption2)
                        .foregroundStyle(.red)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(4)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.red.opacity(0.1))
                        .cornerRadius(4)
                } else if let msg = store.statusMessage {
                    Text(msg)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(4)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.secondary.opacity(0.1))
                        .cornerRadius(4)
                }
            }

            switch store.selectedTab {
            case .list:
                workspacesListView
                if store.addRepoTarget != nil {
                    addRepoSheet
                }
                if store.removeRepoTarget != nil {
                    removeRepoSheet
                }
                if store.editWorkspaceTarget != nil {
                    editWorkspaceSheet
                }
            case .create:
                workspaceCreateView
            case .doctor:
                if store.showSetupWizard {
                    setupWizardView
                } else {
                    doctorView
                        .onAppear { store.doctorTabAppeared() }
                }
            }

            Divider().padding(.vertical, 2)

            HStack {
                Button("Refresh") { store.refreshAll() }
                Spacer()
                Button("Quit") { NSApp.terminate(nil) }
                    .keyboardShortcut("q")
            }
        }
        .padding(12)
        .onAppear {
            store.refreshAll()
        }
        .overlay {
            if store.pruneTarget != nil {
                Color.black.opacity(0.35)
                    .onTapGesture { store.cancelPrune() }
                pruneDialog
            } else if store.discardTarget != nil {
                Color.black.opacity(0.35)
                    .onTapGesture { store.cancelDiscard() }
                discardDialog
            }
        }
        .onAppear {
            store.startAutoRefresh()
        }
        .onDisappear {
            store.stopAutoRefresh()
        }
    }

    // MARK: - Discard Confirmation
    private var discardDialog: some View {
        Group {
            if let target = store.discardTarget {
                VStack(spacing: 10) {
                    HStack(spacing: 6) {
                        Image(systemName: "trash")
                            .foregroundStyle(.red)
                        Text("Discard changes in \(target.repo)?")
                            .font(.headline)
                        Spacer()
                    }
                    Text("Uncommitted changes and untracked files are deleted permanently. Committed work is untouched.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    HStack {
                        Button("Cancel", role: .cancel) { store.cancelDiscard() }
                            .keyboardShortcut(.cancelAction)
                        Spacer()
                        Button("Discard", role: .destructive) {
                            store.confirmDiscard()
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.red)
                    }
                }
                .padding(12)
                .frame(width: 360)
                .background(Color(NSColor.windowBackgroundColor))
                .cornerRadius(10)
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.secondary.opacity(0.4)))
                .shadow(radius: 8)
            }
        }
    }
    
    // MARK: - Prune Confirmation
    //
    // Two-stage on purpose. A dirty workspace only exposes the destructive action
    // after a second, unambiguous confirmation. Clean workspaces confirm once.
    private var pruneDialog: some View {
        Group {
            if let ws = store.pruneTarget {
                let dirty = store.dirtyRepos(in: ws)
                let isDirty = !dirty.isEmpty

                VStack(spacing: 10) {
                    HStack(spacing: 6) {
                        Image(systemName: isDirty ? "exclamationmark.triangle.fill" : "trash")
                            .foregroundStyle(isDirty ? .orange : .secondary)
                        Text("Prune \(ws.name)?")
                            .font(.headline)
                        Spacer()
                    }

                    Text(ws.path)
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)

                    VStack(alignment: .leading, spacing: 3) {
                        Text("\(ws.repos.count) repo(s) will be removed:")
                            .font(.caption)
                        ForEach(ws.repos, id: \.self) { r in
                            HStack(spacing: 6) {
                                Text(r).font(.system(size: 11)).lineLimit(1)
                                Spacer()
                                let n = ws.dirtyCounts[r] ?? 0
                                if n > 0 {
                                    Text("\(n) uncommitted")
                                        .font(.system(size: 9, weight: .medium))
                                        .foregroundStyle(.orange)
                                }
                            }
                        }
                    }

                    if isDirty {
                        Text("Uncommitted changes are deleted permanently. Push or commit first, or cancel.")
                            .font(.caption2)
                            .foregroundStyle(.orange)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    HStack {
                        Button("Cancel", role: .cancel) { store.cancelPrune() }
                            .keyboardShortcut(.cancelAction)
                        Spacer()
                        if isDirty {
                            Toggle("I understand", isOn: $store.pruneAckDestroy)
                                .toggleStyle(.checkbox)
                                .font(.caption)
                            Button("Delete Anyway", role: .destructive) {
                                store.confirmPrune(force: true)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(.red)
                            .disabled(!store.pruneAckDestroy)
                        } else {
                            Button("Prune", role: .destructive) {
                                store.confirmPrune(force: false)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(.red)
                        }
                    }
                }
                .padding(12)
                .frame(width: 420)
                .background(Color(NSColor.windowBackgroundColor))
                .cornerRadius(10)
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.secondary.opacity(0.4)))
                .shadow(radius: 8)
            }
        }
    }

    // MARK: - Edit Workspace Details Sheet
    private var editWorkspaceSheet: some View {
        ZStack {
            Color.black.opacity(0.35)
                .ignoresSafeArea()
                .onTapGesture { store.cancelEditWorkspace() }

            if let _ = store.editWorkspaceTarget {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("Edit Workspace Details")
                            .font(.headline)
                        Spacer()
                        Button {
                            store.cancelEditWorkspace()
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Ticket Key").font(.caption).foregroundStyle(.secondary)
                        TextField("FINX-1234", text: $store.editTicketInput)
                            .textFieldStyle(.roundedBorder)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Name Slug").font(.caption).foregroundStyle(.secondary)
                        TextField("e.g. credit-note-application", text: $store.editNameInput)
                            .textFieldStyle(.roundedBorder)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Notes (Optional)").font(.caption).foregroundStyle(.secondary)
                        TextField("Add optional workspace notes...", text: $store.editNotesInput)
                            .textFieldStyle(.roundedBorder)
                    }

                    let previewDir = "\(store.editTicketInput.uppercased())-\(store.editNameSlug)"
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Preview:").font(.caption2).foregroundStyle(.secondary)
                        Text("~/workspaces/\(previewDir)")
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(.secondary)
                        Text("Branch: \(store.editTicketInput.uppercased())")
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                    .padding(6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.secondary.opacity(0.08))
                    .cornerRadius(6)

                    HStack {
                        Button("Cancel", role: .cancel) { store.cancelEditWorkspace() }
                            .keyboardShortcut(.cancelAction)
                        Spacer()
                        Button("Save Changes") {
                            store.confirmEditWorkspace()
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(store.editTicketInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || store.editNameSlug.isEmpty)
                    }
                }
                .padding(12)
                .frame(width: 420)
                .background(Color(NSColor.windowBackgroundColor))
                .cornerRadius(10)
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.secondary.opacity(0.4)))
                .shadow(radius: 8)
            }
        }
    }

    // MARK: - Workspaces List
    private var workspacesListView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                if let ap = store.activeProvision {
                    provisionCard(ap)
                }
                if store.workspaces.isEmpty && store.activeProvision == nil {
                    VStack(spacing: 8) {
                        Text("No active workspaces.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Button("Create Workspace") {
                            store.selectedTab = .create
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 24)
                } else {
                    ForEach(store.workspaces) { ws in
                        workspaceCard(ws)
                    }
                }
            }
        }
        .frame(maxHeight: .infinity)
    }

    /// Live card for the workspace being built. Replaces a scrolling log with one
    /// row per repo that visibly ticks from Waiting to Ready.
    private func provisionCard(_ ap: WorkspacesStore.ActiveProvision) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                if !ap.finished && ap.failed == nil {
                    ProgressView()
                        .controlSize(.small)
                        .scaleEffect(0.7)
                        .frame(width: 14, height: 14)
                } else {
                    Image(systemName: ap.failed != nil ? "xmark.circle.fill" : "checkmark.circle.fill")
                        .foregroundStyle(ap.failed != nil ? .red : .green)
                        .font(.caption)
                }

                Text(ap.ticket)
                    .font(.subheadline)
                    .fontWeight(.semibold)

                Text(ap.headline)
                    .font(.caption2)
                    .foregroundStyle(ap.failed != nil ? .red : .secondary)

                Spacer()

                if ap.finished || ap.failed != nil {
                    Button {
                        store.dismissActiveProvision()
                    } label: {
                        Image(systemName: "xmark")
                    }
                    .buttonStyle(.borderless)
                    .font(.caption2)
                }
            }

            if let failed = ap.failed {
                Text(failed)
                    .font(.caption2)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(alignment: .leading, spacing: 3) {
                ForEach(ap.repos) { r in
                    HStack(spacing: 6) {
                        phaseIcon(r.phase)
                            .font(.system(size: 9))
                            .frame(width: 12)
                        Text(r.repo)
                            .font(.system(size: 11))
                            .lineLimit(1)
                        Spacer(minLength: 4)
                        Text(r.phase.rawValue)
                            .font(.system(size: 9))
                            .foregroundStyle(.secondary)
                    }
                }
            }

            if ap.indexing {
                ProgressView()
                    .progressViewStyle(.linear)
                    .controlSize(.small)
            }
        }
        .padding(8)
        .background(Color.accentColor.opacity(ap.failed != nil ? 0.06 : 0.10))
        .cornerRadius(6)
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.accentColor.opacity(0.35)))
    }

    private func phaseIcon(_ phase: WorkspaceEngine.ProvisionEvent.RepoPhase) -> some View {
        // One concrete return type; a bare switch can't unify ForegroundStyle<Self>.
        let spec: (String, Color) = switch phase {
        case .waiting: ("circle", Color.secondary.opacity(0.6))
        case .mirror, .worktree: ("circle.dotted", .orange)
        case .indexed: ("checkmark.circle.fill", .green)
        case .skipped: ("minus.circle", .secondary)
        }
        return Image(systemName: spec.0).foregroundStyle(spec.1)
    }

    private func workspaceCard(_ ws: WorkspaceInfo) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(ws.name)
                    .font(.subheadline)
                    .fontWeight(.semibold)
                if ws.isStale {
                    Text("STALE")
                        .font(.system(size: 9, weight: .bold))
                        .padding(.horizontal, 4)
                        .padding(.vertical, 1)
                        .background(Color.orange.opacity(0.2))
                        .foregroundStyle(.orange)
                        .cornerRadius(3)
                }
                Spacer()
                // Actions menu
                Menu {
                    Button("Add Repository…") { store.beginAddRepos(to: ws) }
                    Button("Remove Repository…") { store.beginRemoveRepos(to: ws) }
                    Button("Edit Details…") { store.startEditWorkspace(ws) }
                    Divider()
                    Button("Open in OpenCode") {
                        store.openInOpenCode(workspace: ws)
                    }
                    Button("Open in \(store.preferredTerminalName)") {
                        store.openInITerm(workspace: ws)
                    }
                    Button("Open in Terminal") {
                        store.openInTerminal(workspace: ws)
                    }
                    if store.hasCursor {
                        Button("Open in Cursor") { store.openInCursor(workspace: ws) }
                    }
                    if store.hasOpenCodeDesktop {
                        Divider()
                        Button("Reveal for OpenCode Desktop…") {
                            store.revealInFinder(workspace: ws)
                        }
                    }
                    Divider()
                    Button("Re-index MCP Graph") { store.reindex(workspace: ws) }
                    Divider()
                    Button("Prune Workspace…", role: .destructive) { store.requestPrune(ws) }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .menuStyle(.borderlessButton)
            }

            // CMB Badge
            HStack(spacing: 4) {
                Circle()
                    .fill(ws.hasMcpIndex ? Color.green : Color.orange)
                    .frame(width: 6, height: 6)
                Text(ws.hasMcpIndex ? "CMB Graph Ready" : "Index Missing")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            // Repos inside
            VStack(alignment: .leading, spacing: 3) {
                ForEach(ws.repos, id: \.self) { repo in
                    VStack(alignment: .leading, spacing: 3) {
                        HStack {
                            Text(repo)
                                .font(.caption2)
                                .foregroundStyle(.primary)
                            Spacer()
                            let br = ws.branches[repo] ?? "main"
                            let dirty = ws.dirtyCounts[repo] ?? 0
                            Text(br)
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundStyle(.secondary)
                            if dirty > 0 {
                                // Clickable: opens the file list so the count is
                                // something you can act on, not just a warning.
                                Button {
                                    store.toggleDirtyFiles(workspace: ws, repo: repo)
                                } label: {
                                    HStack(spacing: 2) {
                                        Text("\(dirty)")
                                        Text(store.expandedRepo?.repo == repo ? "dirty ▾" : "dirty ▸")
                                    }
                                    .font(.system(size: 9))
                                    .padding(.horizontal, 3)
                                    .background(Color.yellow.opacity(0.2))
                                    .foregroundStyle(.yellow)
                                    .cornerRadius(2)
                                }
                                .buttonStyle(.plain)
                                .help("Uncommitted changes in \(repo). Click to list them.")
                            }
                        }
                        
                        if store.expandedRepo?.repo == repo, store.expandedRepo?.workspaceName == ws.name {
                            dirtyFilePanel(workspace: ws, repo: repo)
                        }
                    }
                }
            }
        }
        .padding(8)
        .background(Color(NSColor.controlBackgroundColor))
        .cornerRadius(6)
    }
    
    /// Expanded dirty-file list with the two actions that make the badge worth
    /// showing: snapshot the work, or throw it away.
    private func dirtyFilePanel(workspace: WorkspaceInfo, repo: String) -> some View {
        let files = store.dirtyFileLists[repo] ?? []
        return VStack(alignment: .leading, spacing: 3) {
            if files.isEmpty {
                Text("No uncommitted changes.")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            } else {
                ForEach(files) { f in
                    HStack(spacing: 5) {
                        Text(f.label)
                            .font(.system(size: 9, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .frame(width: 52, alignment: .leading)
                        Text(f.path)
                            .font(.system(size: 10, design: .monospaced))
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                }
            }
            
            HStack(spacing: 6) {
                Button {
                    store.commitRepo(workspace, repo: repo)
                } label: {
                    Text(store.isWorking ? "Working…" : "Commit all")
                }
                .controlSize(.mini)
                .disabled(store.isWorking || files.isEmpty)
                
                Button {
                    store.requestDiscard(workspace, repo: repo)
                } label: {
                    Text("Discard")
                }
                .controlSize(.mini)
                .buttonStyle(.borderless)
                .foregroundStyle(.red)
                .disabled(store.isWorking || files.isEmpty)
                
                Spacer()
            }
            .padding(.top, 2)
        }
        .padding(6)
        .background(Color.secondary.opacity(0.08))
        .cornerRadius(4)
    }

    // MARK: - Create View
    private var workspaceCreateView: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Create Worktree Workspace")
                .font(.headline)

            TextField("Ticket ID (e.g. FINX-1234)", text: $store.ticketInput)
                .textFieldStyle(.roundedBorder)

            HStack(spacing: 6) {
                TextField("Name (e.g. credit-note-application)", text: $store.nameInput)
                    .textFieldStyle(.roundedBorder)
                Text("\(store.nameSlug.count)/\(WorkspaceEngine.maxNameLength)")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(store.nameSlug.count >= WorkspaceEngine.maxNameLength ? Color.red : Color.secondary)
            }

            // Live preview of the resulting directory name.
            if !store.ticketInput.trimmingCharacters(in: .whitespaces).isEmpty, !store.nameSlug.isEmpty {
                Text("\(store.ticketInput.trimmingCharacters(in: .whitespaces).uppercased())-\(store.nameSlug)")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            HStack(spacing: 8) {
                TextField("Search \(store.configuredRepos.count) repos…", text: $store.repoSearchText)
                    .textFieldStyle(.roundedBorder)
                    .controlSize(.small)

                Button(store.isSyncingRepos || store.isSyncingUsage ? "…" : "Sync") {
                    // Refresh BOTH the repo list and the activity ranking. The ranking
                    // used to survive the Sync untouched, so a stale cache kept the
                    // list in alphabetical order with no way to force a refresh.
                    store.syncRepos()
                    store.syncUsageIfStale(force: true)
                }
                .controlSize(.small)
                .disabled(store.isSyncingRepos || store.isSyncingUsage)
                .help("Re-fetch repo list and activity ranking from GitHub")
            }

            HStack {
                Toggle(isOn: Binding(
                    get: { store.allVisibleSelected },
                    set: { store.toggleAllRepos($0) }
                )) {
                    Text(store.repoSearchText.isEmpty ? "Select all" : "Select all shown")
                        .font(.callout)
                }
                .toggleStyle(.checkbox)

                Spacer()

                Text("\(store.selectedRepoNames.count) selected")
                    .font(.callout.monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            Divider()

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 1) {
                    ForEach(store.visibleRepos) { repo in
                        Toggle(isOn: Binding(
                            get: { store.selectedRepoNames.contains(repo.name) },
                            set: { isSelected in
                                if isSelected { store.selectedRepoNames.insert(repo.name) }
                                else { store.selectedRepoNames.remove(repo.name) }
                            }
                        )) {
                            HStack(spacing: 6) {
                                Text(repo.name)
                                    .font(.system(size: 12))
                                    .lineLimit(1)
                                Spacer(minLength: 4)
                                if store.hasUsage {
                                    let prs = store.repoUsage?.prCounts[repo.name] ?? 0
                                    if prs > 0 {
                                        Text("\(prs) PR")
                                            .font(.system(size: 9, design: .monospaced))
                                            .padding(.horizontal, 4)
                                            .padding(.vertical, 1)
                                            .background(Color.accentColor.opacity(0.18))
                                            .foregroundStyle(Color.accentColor)
                                            .cornerRadius(3)
                                    }
                                }
                            }
                        }
                        .toggleStyle(.checkbox)
                        .padding(.vertical, 1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: .infinity)

            HStack {
                Button(store.isProvisioning ? "Provisioning…" : "Provision & Index") {
                    store.createWorkspace()
                }
                .buttonStyle(.borderedProminent)
                .disabled(store.isProvisioning || store.selectedRepoNames.isEmpty)
                Spacer()
                Text("\(store.visibleRepos.count) shown")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.tertiary)
            }
        }
    }

    // MARK: - Add Repo Sheet
    private var addRepoSheet: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Add to \(store.addRepoTarget?.name ?? "")")
                    .font(.headline)
                Spacer()
                Button("Cancel") { store.cancelAddRepos() }
                    .controlSize(.small)
                    .disabled(store.isAddingRepos)
            }

            TextField("Search repos…", text: $store.addRepoSearch)
                .textFieldStyle(.roundedBorder)
                .controlSize(.small)

            HStack {
                Toggle(isOn: Binding(
                    get: {
                        let c = store.addRepoCandidates
                        return !c.isEmpty && c.allSatisfy { store.addRepoSelection.contains($0.name) }
                    },
                    set: { on in
                        store.addRepoSelection = on
                            ? Set(store.addRepoCandidates.map { $0.name })
                            : []
                    }
                )) {
                    Text("Select all shown").font(.callout)
                }
                .toggleStyle(.checkbox)

                Spacer()
                Text("\(store.addRepoSelection.count) selected")
                    .font(.callout.monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 1) {
                    ForEach(store.addRepoCandidates) { repo in
                        Toggle(isOn: Binding(
                            get: { store.addRepoSelection.contains(repo.name) },
                            set: { sel in
                                if sel { store.addRepoSelection.insert(repo.name) }
                                else { store.addRepoSelection.remove(repo.name) }
                            }
                        )) {
                            HStack(spacing: 6) {
                                Text(repo.name)
                                    .font(.system(size: 12))
                                    .lineLimit(1)
                                Spacer(minLength: 4)
                                let prs = store.repoUsage?.prCounts[repo.name] ?? 0
                                if prs > 0 {
                                    Text("\(prs) PR")
                                        .font(.system(size: 9, design: .monospaced))
                                        .padding(.horizontal, 4)
                                        .padding(.vertical, 1)
                                        .background(Color.accentColor.opacity(0.18))
                                        .foregroundStyle(Color.accentColor)
                                        .cornerRadius(3)
                                }
                            }
                        }
                        .toggleStyle(.checkbox)
                        .padding(.vertical, 1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(height: 200)

            HStack {
                Button(store.isAddingRepos ? "Adding…" : "Add & Index") {
                    store.commitAddRepos()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .disabled(store.isAddingRepos || store.addRepoSelection.isEmpty)
                Spacer()
                Text("\(store.addRepoCandidates.count) available")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(10)
        .background(Color(NSColor.controlBackgroundColor))
        .cornerRadius(8)
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.secondary.opacity(0.3)))
    }

    // MARK: - Remove Repo Sheet
    private var removeRepoSheet: some View {
        let dirty = store.removeDirtyRepos
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Remove from \(store.removeRepoTarget?.name ?? "")")
                    .font(.headline)
                Spacer()
                Button("Cancel") { store.cancelRemoveRepos() }
                    .controlSize(.small)
                    .disabled(store.isRemovingRepos)
            }

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 1) {
                    ForEach(store.removeRepoTarget?.repos ?? [], id: \.self) { repo in
                        Toggle(isOn: Binding(
                            get: { store.removeRepoSelection.contains(repo) },
                            set: { sel in
                                if sel { store.removeRepoSelection.insert(repo) }
                                else { store.removeRepoSelection.remove(repo) }
                                store.removeAckDirty = false
                            }
                        )) {
                            HStack(spacing: 6) {
                                Text(repo)
                                    .font(.system(size: 12))
                                    .lineLimit(1)
                                Spacer(minLength: 4)
                                let n = store.removeRepoTarget?.dirtyCounts[repo] ?? 0
                                if n > 0 {
                                    Text("\(n) uncommitted")
                                        .font(.system(size: 9, weight: .medium))
                                        .foregroundStyle(.orange)
                                }
                            }
                        }
                        .toggleStyle(.checkbox)
                        .padding(.vertical, 1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(height: 150)

            if !dirty.isEmpty {
                Text("\(dirty.count) selected repo(s) have uncommitted changes. Removing discards them.")
                    .font(.caption2)
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Toggle("I understand", isOn: $store.removeAckDirty)
                    .toggleStyle(.checkbox)
                    .font(.caption)
            }

            Text("Branches are kept in the mirror. Re-add any time with Add Repository…")
                .font(.system(size: 9))
                .foregroundStyle(.tertiary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)

            HStack {
                Button(store.isRemovingRepos ? "Removing…" : "Remove") {
                    store.commitRemoveRepos()
                }
                .buttonStyle(.borderedProminent)
                .tint(.red)
                .controlSize(.small)
                .disabled(store.isRemovingRepos
                          || store.removeRepoSelection.isEmpty
                          || (!dirty.isEmpty && !store.removeAckDirty))
                Spacer()
                Text("\(store.removeRepoSelection.count) selected")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(10)
        .background(Color(NSColor.controlBackgroundColor))
        .cornerRadius(8)
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.secondary.opacity(0.3)))
    }

    // MARK: - Doctor View
    private var doctorView: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text("Doctor")
                    .font(.headline)
                Spacer()
                Button("Wizard") {
                    let missing = store.doctorItems.filter { !$0.installed && $0.installCommand != nil }.map { $0.id }
                    store.selectedWizardItemIDs = Set(missing)
                    store.showSetupWizard = true
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(store.isRunningDoctor)
                Button(store.isRunningDoctor ? "Checking…" : "Re-check") {
                    store.refreshDoctor(force: true)
                }
                .controlSize(.small)
                .disabled(store.isRunningDoctor)
                Button("Fix missing") {
                    store.runDoctorFixes()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .disabled(store.isRunningDoctor)
                Button("Update all") {
                    store.updateAllInstalledTools()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(store.isRunningDoctor)
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    doctorSection(
                        title: "Required Tools",
                        subtitle: "Workspace creation depends on these.",
                        items: store.doctorItems.filter { $0.category == "tool" }
                    )
                    doctorSection(
                        title: "Coding Agents",
                        subtitle: "Optional. Install only the ones you use.",
                        items: store.doctorItems.filter { $0.category == "agent" }
                    )
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: .infinity)
        }
    }
    
    private func doctorSection(title: String, subtitle: String, items: [DoctorItem]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.subheadline).fontWeight(.semibold)
                Text(subtitle).font(.caption2).foregroundStyle(.secondary)
            }
            
            if items.isEmpty {
                Text("Checking…")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
            
            ForEach(items) { item in
                HStack(alignment: .center, spacing: 8) {
                    Image(systemName: item.installed ? "checkmark.circle.fill" : (item.required ? "xmark.circle.fill" : "circle.dashed"))
                        .foregroundStyle(item.installed ? .green : (item.required ? .red : .secondary))
                        .font(.caption)
                    
                    VStack(alignment: .leading, spacing: 1) {
                        Text(item.name)
                            .font(.callout)
                            .fontWeight(.medium)
                        if let d = item.details, item.installed || item.required {
                            Text(d).font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1)
                        } else if let ver = item.version {
                            Text(ver).font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }
                    
                    Spacer(minLength: 4)
                    
                    if !item.installed, let _ = item.installCommand {
                        Button("Install") {
                            store.install(item)
                        }
                        .controlSize(.mini)
                        .buttonStyle(.borderedProminent)
                        .disabled(store.installingItemID == item.id)
                    } else if item.installed, let _ = item.updateCommand {
                        Button("Update") {
                            store.update(item)
                        }
                        .controlSize(.mini)
                        .buttonStyle(.bordered)
                        .disabled(store.installingItemID == item.id)
                    }

                    if let cmd = item.installCommand {
                        Button {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(cmd, forType: .string)
                            store.flash("Copied: \(cmd)", owner: .doctor)
                        } label: {
                            Image(systemName: "doc.on.doc")
                                .font(.system(size: 10))
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(.secondary)
                        .help("Copy command: \(cmd)")
                    }
                }
                .padding(.vertical, 2)
            }
        }
    }

    // MARK: - Interactive Setup Wizard
    private var setupWizardView: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Interactive Setup Wizard")
                        .font(.headline)
                    Text("Choose tools and agents to install step-by-step:")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Close") {
                    store.showSetupWizard = false
                }
                .controlSize(.small)
            }

            HStack(spacing: 8) {
                Button("Select Missing") {
                    let missing = store.doctorItems.filter { !$0.installed && $0.installCommand != nil }.map { $0.id }
                    store.selectedWizardItemIDs = Set(missing)
                }
                .controlSize(.mini)
                .buttonStyle(.bordered)

                Button("Select All") {
                    let all = store.doctorItems.filter { $0.installCommand != nil }.map { $0.id }
                    store.selectedWizardItemIDs = Set(all)
                }
                .controlSize(.mini)
                .buttonStyle(.bordered)

                Button("Clear") {
                    store.selectedWizardItemIDs.removeAll()
                }
                .controlSize(.mini)
                .buttonStyle(.bordered)

                Spacer()
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    wizardCategorySection(
                        title: "1. Core & Git Transport",
                        items: store.doctorItems.filter { ["git", "gh (GitHub CLI)", "Git clone auth", "ws CLI"].contains($0.name) }
                    )

                    wizardCategorySection(
                        title: "2. Language Runtimes",
                        items: store.doctorItems.filter { ["node", "python3"].contains($0.name) }
                    )

                    wizardCategorySection(
                        title: "3. AI Coding Agents & Code Graph",
                        items: store.doctorItems.filter { ["OpenCode Desktop", "OpenCode", "Claude Code", "Codex", "codebase-memory-mcp"].contains($0.name) }
                    )

                    wizardCategorySection(
                        title: "4. Developer Terminals & Editors",
                        items: store.doctorItems.filter { ["iTerm2", "Cursor"].contains($0.name) }
                    )
                }
                .padding(.vertical, 2)
            }
            .frame(maxHeight: .infinity)

            Divider()

            HStack {
                Text("\(store.selectedWizardItemIDs.count) selected")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Cancel") {
                    store.showSetupWizard = false
                }
                .controlSize(.small)

                Button(store.isRunningDoctor ? "Installing..." : "Install Selected (\(store.selectedWizardItemIDs.count))") {
                    store.installSelected(itemIDs: store.selectedWizardItemIDs)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .disabled(store.selectedWizardItemIDs.isEmpty || store.isRunningDoctor)
            }
        }
    }

    private func wizardCategorySection(title: String, items: [DoctorItem]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)

            ForEach(items) { item in
                let isSelected = store.selectedWizardItemIDs.contains(item.id)
                HStack(spacing: 8) {
                    Button {
                        if isSelected {
                            store.selectedWizardItemIDs.remove(item.id)
                        } else {
                            store.selectedWizardItemIDs.insert(item.id)
                        }
                    } label: {
                        Image(systemName: isSelected ? "checkmark.square.fill" : "square")
                            .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
                    }
                    .buttonStyle(.plain)

                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 4) {
                            Text(item.name)
                                .font(.system(size: 12, weight: .medium))
                            if item.installed {
                                Text("Installed")
                                    .font(.system(size: 9))
                                    .foregroundStyle(.green)
                            } else {
                                Text("Missing")
                                    .font(.system(size: 9))
                                    .foregroundStyle(item.required ? .red : .orange)
                            }
                        }
                        if let d = item.details {
                            Text(d)
                                .font(.system(size: 10))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }

                    Spacer()
                }
                .padding(4)
                .background(isSelected ? Color.accentColor.opacity(0.08) : Color.clear)
                .cornerRadius(4)
            }
        }
        .padding(8)
        .background(Color(NSColor.controlBackgroundColor).opacity(0.4))
        .cornerRadius(6)
    }
}
