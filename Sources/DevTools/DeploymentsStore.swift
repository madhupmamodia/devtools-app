import Foundation
@preconcurrency import Combine
import SwiftUI
import AppKit
import UserNotifications
import WorkspaceCore

@MainActor
public final class DeploymentsStore: ObservableObject {
    @Published public var runs: [DeploymentRun] = []
    @Published public var isChecking: Bool = false
    @Published public var inputURL: String = ""
    @Published public var statusMessage: String? = nil
    @Published public var statusError: String? = nil
    @Published public var lastChecked: Date? = nil
    @Published public var notificationsAuthorized: Bool = false

    public let pollIntervalSeconds: TimeInterval = 120 // 2 minutes

    private var pollTimer: AnyCancellable?
    private let engine = DeploymentTrackerEngine.shared

    public init() {
        self.runs = engine.loadRuns()
        requestNotificationPermission()
        startPolling()

        // If we have active runs on launch, check them right away
        if runs.contains(where: { !$0.isCompleted }) {
            Task {
                await checkAllRuns()
            }
        }
    }

    public func stopPolling() {
        pollTimer?.cancel()
        pollTimer = nil
    }

    // MARK: - Notifications

    public func requestNotificationPermission() {
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
            Task { @MainActor in
                self.notificationsAuthorized = granted
            }
        }
    }

    public func sendNotification(for run: DeploymentRun, forceSound: Bool = true) {
        let repo = run.repo
        let workflow = run.workflowName
        let runIdStr = "#\(run.runId)"
        let branchStr = run.branch.map { " (\($0))" } ?? ""

        let title: String
        let subtitle: String = "\(repo) \(runIdStr)"
        let body: String
        let soundName: String

        switch run.conclusion?.lowercased() {
        case "success":
            title = "Deployment Succeeded ✅"
            body = "\(workflow)\(branchStr) finished successfully."
            soundName = "Glass"
        case "failure":
            title = "Deployment Failed ❌"
            if let step = run.failedStep, !step.isEmpty {
                body = "\(workflow) failed at: \(step)"
            } else {
                body = "\(workflow)\(branchStr) failed."
            }
            soundName = "Basso"
        case "cancelled":
            title = "Deployment Cancelled ⚠️"
            body = "\(workflow)\(branchStr) was cancelled."
            soundName = "Bottle"
        default:
            let statusText = run.conclusion?.capitalized ?? run.status.capitalized
            title = "Deployment \(statusText)"
            body = "\(workflow)\(branchStr) status: \(statusText)"
            soundName = "Pop"
        }

        // 1. Play immediate system sound
        if forceSound {
            NSSound(named: NSSound.Name(soundName))?.play()
        }

        // 2. Guaranteed native macOS banner via osascript
        DeploymentTrackerEngine.postSystemNotification(
            title: title,
            subtitle: subtitle,
            body: body,
            soundName: soundName
        )

        // 3. Post to UNUserNotificationCenter for notification history
        let content = UNMutableNotificationContent()
        content.title = title
        content.subtitle = subtitle
        content.body = body
        content.sound = .default

        let req = UNNotificationRequest(
            identifier: "deploy.\(run.id).\(Date().timeIntervalSince1970)",
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(req) { err in
            if let err {
                NSLog("[Deployments] UNUserNotificationCenter notice: %@", err.localizedDescription)
            }
        }
    }

    // MARK: - Polling

    public func startPolling() {
        pollTimer?.cancel()
        pollTimer = Timer.publish(every: pollIntervalSeconds, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in
                guard let self else { return }
                // Only poll if there's at least one active run
                if self.runs.contains(where: { !$0.isCompleted }) {
                    Task {
                        await self.checkAllRuns()
                    }
                }
            }
    }

    // MARK: - Actions

    public func addRun(from urlString: String) {
        statusError = nil
        statusMessage = nil

        let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        guard let parsed = DeploymentTrackerEngine.parseGitHubRunURL(trimmed) else {
            statusError = "Invalid GitHub Actions run URL.\nExpected: https://github.com/owner/repo/actions/runs/<id>"
            return
        }

        let runIdentifier = "\(parsed.owner)/\(parsed.repo)/\(parsed.runId)"
        let canonicalURL = "https://github.com/\(parsed.owner)/\(parsed.repo)/actions/runs/\(parsed.runId)"

        // If already tracked, refresh it and notify if finished
        if let idx = runs.firstIndex(where: { $0.id == runIdentifier }) {
            statusMessage = "Refreshing \(parsed.repo) #\(parsed.runId)..."
            let existing = runs[idx]
            inputURL = ""
            Task {
                await checkSingleRun(existing.id, notifyIfCompleted: true)
            }
            return
        }

        let newRun = DeploymentRun(
            id: runIdentifier,
            url: canonicalURL,
            owner: parsed.owner,
            repo: parsed.repo,
            runId: parsed.runId,
            workflowName: "Checking status...",
            displayTitle: "Workflow Run #\(parsed.runId)",
            status: "queued",
            isNotified: false
        )

        runs.insert(newRun, at: 0)
        engine.saveRuns(runs)
        inputURL = ""
        statusMessage = "Checking deployment for \(parsed.repo)..."

        Task {
            await checkSingleRun(newRun.id, notifyIfCompleted: true)
        }
    }

    public func checkAllRuns(force: Bool = false) async {
        guard !isChecking else { return }
        isChecking = true
        defer {
            isChecking = false
            lastChecked = Date()
        }

        var updatedList = runs
        var anyChanged = false

        for i in 0..<updatedList.count {
            let run = updatedList[i]
            // Skip already completed unless force refresh
            if run.isCompleted && !force { continue }

            let (updated, transitioned) = await engine.updateRunRecord(run)
            var finalRun = updated

            if updated.isCompleted && (transitioned || !finalRun.isNotified) {
                finalRun.isNotified = true
                sendNotification(for: finalRun)
                statusMessage = "Deployment \(finalRun.conclusion?.capitalized ?? finalRun.status.capitalized): \(finalRun.workflowName)"
            }

            if finalRun != run {
                updatedList[i] = finalRun
                anyChanged = true
            }
        }

        if anyChanged {
            runs = updatedList
            engine.saveRuns(runs)
        }
    }

    public func checkSingleRun(_ id: String, notifyIfCompleted: Bool = false) async {
        guard let idx = runs.firstIndex(where: { $0.id == id }) else { return }
        isChecking = true
        defer { isChecking = false }

        let current = runs[idx]
        let (updated, transitioned) = await engine.updateRunRecord(current)
        var finalRun = updated

        if updated.isCompleted && (transitioned || notifyIfCompleted || !finalRun.isNotified) {
            finalRun.isNotified = true
            sendNotification(for: finalRun)
            statusMessage = "Deployment \(finalRun.conclusion?.capitalized ?? finalRun.status.capitalized): \(finalRun.workflowName)"
        }

        if let freshIdx = runs.firstIndex(where: { $0.id == id }) {
            runs[freshIdx] = finalRun
            engine.saveRuns(runs)
        }
        lastChecked = Date()
    }

    public func removeRun(_ id: String) {
        runs.removeAll(where: { $0.id == id })
        engine.saveRuns(runs)
    }

    public func clearCompleted() {
        runs.removeAll(where: { $0.isCompleted })
        engine.saveRuns(runs)
        statusMessage = "Cleared completed deployments"
    }

    public func openInBrowser(_ run: DeploymentRun) {
        if let url = URL(string: run.url) {
            NSWorkspace.shared.open(url)
        }
    }

    public func pasteClipboard() {
        if let string = NSPasteboard.general.string(forType: .string) {
            let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
            if DeploymentTrackerEngine.parseGitHubRunURL(trimmed) != nil {
                inputURL = trimmed
                addRun(from: trimmed)
            } else {
                inputURL = trimmed
            }
        }
    }
}
