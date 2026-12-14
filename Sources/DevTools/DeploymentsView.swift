import SwiftUI
import WorkspaceCore

public struct DeploymentsRootView: View {
    @ObservedObject var store: DeploymentsStore
    @FocusState private var isInputFocused: Bool

    public init(store: DeploymentsStore) {
        self.store = store
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // Header
            headerBar

            // Input Form
            inputBar

            // Status / Error Banner
            if let err = store.statusError {
                Text(err)
                    .font(.caption2)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.red.opacity(0.1))
                    .cornerRadius(6)
            } else if let msg = store.statusMessage {
                Text(msg)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.secondary.opacity(0.1))
                    .cornerRadius(6)
            }

            // Runs List
            if store.runs.isEmpty {
                emptyStateView
            } else {
                runsListView
            }

            Divider()

            // Footer
            footerBar
        }
        .padding(12)
        .frame(width: 440)
    }

    // MARK: - Header Bar

    private var headerBar: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Deployment Tracker")
                    .font(.headline)
                HStack(spacing: 6) {
                    let activeCount = store.runs.filter { !$0.isCompleted }.count
                    if activeCount > 0 {
                        HStack(spacing: 4) {
                            Circle()
                                .fill(Color.orange)
                                .frame(width: 7, height: 7)
                            Text("\(activeCount) in progress")
                                .font(.caption2)
                                .foregroundStyle(.orange)
                        }
                    } else if !store.runs.isEmpty {
                        Text("All completed")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    } else {
                        Text("Track GitHub Actions deployments")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Spacer()

            Button {
                Task {
                    await store.checkAllRuns(force: true)
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.clockwise")
                        .rotationEffect(.degrees(store.isChecking ? 360 : 0))
                        .animation(store.isChecking ? Animation.linear(duration: 1).repeatForever(autoreverses: false) : .default, value: store.isChecking)
                    Text("Refresh")
                }
                .font(.caption)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .disabled(store.isChecking)
        }
    }

    // MARK: - Input Bar

    private var inputBar: some View {
        HStack(spacing: 6) {
            TextField("Paste GitHub Actions run URL...", text: $store.inputURL)
                .textFieldStyle(.roundedBorder)
                .font(.caption)
                .focused($isInputFocused)
                .onSubmit {
                    submitURL()
                }

            Button {
                store.pasteClipboard()
            } label: {
                Image(systemName: "doc.on.clipboard")
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .help("Paste from clipboard")

            Button {
                submitURL()
            } label: {
                Text("Track")
                    .fontWeight(.medium)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
            .disabled(store.inputURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
    }

    private func submitURL() {
        let text = store.inputURL
        guard !text.isEmpty else { return }
        store.addRun(from: text)
        isInputFocused = false
    }

    // MARK: - Empty State

    private var emptyStateView: some View {
        VStack(spacing: 12) {
            Spacer()
            Image(systemName: "shippingbox.and.arrow.backward")
                .font(.system(size: 36))
                .foregroundStyle(.secondary)

            Text("No Active Deployments")
                .font(.subheadline)
                .fontWeight(.medium)

            Text("Paste any GitHub Actions workflow run link above to track it.\nDevTools polls status every 2 minutes and notifies you when the deployment succeeds or fails.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 20)

            VStack(alignment: .leading, spacing: 4) {
                Text("Example:")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Text("https://github.com/Multiplier-Core/customer-integration-service/actions/runs/49233712618")
                    .font(.system(size: 9, design: .monospaced))
                    .foregroundStyle(.blue)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .onTapGesture {
                        store.inputURL = "https://github.com/Multiplier-Core/customer-integration-service/actions/runs/49233712618"
                    }
            }
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.secondary.opacity(0.08))
            .cornerRadius(6)

            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.vertical, 16)
    }

    // MARK: - Runs List

    private var runsListView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                let activeRuns = store.runs.filter { !$0.isCompleted }
                let completedRuns = store.runs.filter { $0.isCompleted }

                if !activeRuns.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("IN PROGRESS (\(activeRuns.count))")
                                .font(.caption2)
                                .fontWeight(.bold)
                                .foregroundStyle(.secondary)
                            Spacer()
                        }
                        ForEach(activeRuns) { run in
                            deploymentCard(run: run, isActive: true)
                        }
                    }
                }

                if !completedRuns.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("RECENT & COMPLETED (\(completedRuns.count))")
                                .font(.caption2)
                                .fontWeight(.bold)
                                .foregroundStyle(.secondary)
                            Spacer()
                        }
                        ForEach(completedRuns) { run in
                            deploymentCard(run: run, isActive: false)
                        }
                    }
                }
            }
            .padding(.vertical, 2)
        }
        .frame(maxHeight: .infinity)
    }

    // MARK: - Deployment Card

    private func deploymentCard(run: DeploymentRun, isActive: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            // Top row: Repo + Status Pill + Actions
            HStack(alignment: .center, spacing: 6) {
                // Status icon
                statusIcon(run: run)

                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 4) {
                        Text(run.repo)
                            .font(.system(size: 13, weight: .semibold))
                            .lineLimit(1)
                        Text("#\(run.runId)")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }

                    Text(run.displayTitle.isEmpty ? run.workflowName : run.displayTitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer()

                // Status Badge
                statusBadge(run: run)

                // Quick actions
                Menu {
                    Button("Open in GitHub") {
                        store.openInBrowser(run)
                    }
                    Button("Check Now") {
                        Task {
                            await store.checkSingleRun(run.id)
                        }
                    }
                    Divider()
                    Button("Remove", role: .destructive) {
                        store.removeRun(run.id)
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(width: 18, height: 18)
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
            }

            // Metadata row: Branch, Commit, Actor
            HStack(spacing: 8) {
                if let branch = run.branch, !branch.isEmpty {
                    HStack(spacing: 2) {
                        Image(systemName: "arrow.triangle.branch")
                            .font(.system(size: 9))
                        Text(branch)
                            .font(.system(size: 10, design: .monospaced))
                    }
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(Color.secondary.opacity(0.12))
                    .cornerRadius(4)
                }

                if let sha = run.shortSha {
                    Text(sha)
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(.secondary)
                }

                if let actor = run.actor, !actor.isEmpty {
                    HStack(spacing: 2) {
                        Image(systemName: "person.crop.circle")
                            .font(.system(size: 9))
                        Text(actor)
                            .font(.system(size: 10))
                    }
                    .foregroundStyle(.secondary)
                }

                Spacer()

                // Timestamp
                if let timeText = timeDescription(for: run) {
                    Text(timeText)
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                }
            }

            // Step Detail (Current running step or Failed step)
            if let step = run.failedStep, !step.isEmpty {
                HStack(spacing: 4) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 9))
                        .foregroundStyle(.red)
                    Text("Failed at: \(step)")
                        .font(.system(size: 10))
                        .foregroundStyle(.red)
                        .lineLimit(1)
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.red.opacity(0.08))
                .cornerRadius(4)
            } else if let step = run.currentStep, !step.isEmpty {
                HStack(spacing: 4) {
                    ProgressView()
                        .controlSize(.mini)
                    Text("Step: \(step)")
                        .font(.system(size: 10))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.orange.opacity(0.08))
                .cornerRadius(4)
            } else if let err = run.lastError {
                Text(err)
                    .font(.system(size: 9))
                    .foregroundStyle(.red)
                    .lineLimit(1)
            }
        }
        .padding(10)
        .background(Color(NSColor.controlBackgroundColor).opacity(0.5))
        .cornerRadius(8)
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(isActive ? Color.orange.opacity(0.4) : Color.secondary.opacity(0.2), lineWidth: 1)
        )
        .contentShape(Rectangle())
        .onTapGesture {
            store.openInBrowser(run)
        }
    }

    // MARK: - Helpers

    @ViewBuilder
    private func statusIcon(run: DeploymentRun) -> some View {
        switch run.conclusion?.lowercased() {
        case "success":
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(.green)
                .font(.system(size: 14))
        case "failure":
            Image(systemName: "xmark.circle.fill")
                .foregroundStyle(.red)
                .font(.system(size: 14))
        case "cancelled":
            Image(systemName: "slash.circle.fill")
                .foregroundStyle(.secondary)
                .font(.system(size: 14))
        default:
            if run.status.lowercased() == "in_progress" {
                ProgressView()
                    .controlSize(.small)
            } else {
                Image(systemName: "clock.fill")
                    .foregroundStyle(.yellow)
                    .font(.system(size: 14))
            }
        }
    }

    @ViewBuilder
    private func statusBadge(run: DeploymentRun) -> some View {
        let (label, fgColor, bgColor): (String, Color, Color) = {
            if let c = run.conclusion?.lowercased() {
                switch c {
                case "success": return ("Succeeded", .green, Color.green.opacity(0.12))
                case "failure": return ("Failed", .red, Color.red.opacity(0.12))
                case "cancelled": return ("Cancelled", .secondary, Color.secondary.opacity(0.12))
                case "timed_out": return ("Timed Out", .red, Color.red.opacity(0.12))
                default: return (c.capitalized, .secondary, Color.secondary.opacity(0.12))
                }
            }
            switch run.status.lowercased() {
            case "in_progress": return ("In Progress", .orange, Color.orange.opacity(0.12))
            case "queued": return ("Queued", .yellow, Color.yellow.opacity(0.12))
            default: return (run.status.capitalized, .secondary, Color.secondary.opacity(0.12))
            }
        }()

        Text(label)
            .font(.system(size: 10, weight: .medium))
            .foregroundStyle(fgColor)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(bgColor)
            .cornerRadius(4)
    }

    private func timeDescription(for run: DeploymentRun) -> String? {
        if let completed = run.completedAt, let started = run.runStartedAt ?? run.createdAt {
            let seconds = Int(completed.timeIntervalSince(started))
            if seconds >= 60 {
                return "Took \(seconds / 60)m \(seconds % 60)s"
            } else {
                return "Took \(seconds)s"
            }
        } else if let started = run.runStartedAt ?? run.createdAt {
            let elapsed = Int(Date().timeIntervalSince(started))
            if elapsed >= 60 {
                return "Started \(elapsed / 60)m ago"
            } else {
                return "Started \(elapsed)s ago"
            }
        }
        return nil
    }

    // MARK: - Footer Bar

    private var footerBar: some View {
        HStack(spacing: 8) {
            Text("Auto-checks every 2 mins")
                .font(.caption2)
                .foregroundStyle(.secondary)

            if let lc = store.lastChecked {
                Text("• Checked \(timeAgo(lc))")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            if store.runs.contains(where: { $0.isCompleted }) {
                Button("Clear Completed") {
                    store.clearCompleted()
                }
                .buttonStyle(.plain)
                .font(.caption2)
                .foregroundStyle(.secondary)
            }
        }
    }

    private func timeAgo(_ date: Date) -> String {
        let diff = Int(Date().timeIntervalSince(date))
        if diff < 5 { return "just now" }
        if diff < 60 { return "\(diff)s ago" }
        return "\(diff / 60)m ago"
    }
}
