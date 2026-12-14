import Foundation

// MARK: - Models

public struct DeploymentRun: Identifiable, Codable, Equatable, Sendable {
    public let id: String // "\(owner)/\(repo)/\(runId)"
    public let url: String
    public let owner: String
    public let repo: String
    public let runId: Int64
    public var workflowName: String
    public var displayTitle: String
    public var branch: String?
    public var commitSha: String?
    public var actor: String?
    public var status: String // "queued", "in_progress", "completed", "unknown"
    public var conclusion: String? // "success", "failure", "cancelled", etc.
    public var currentJob: String?
    public var currentStep: String?
    public var failedStep: String?
    public var createdAt: Date?
    public var runStartedAt: Date?
    public var updatedAt: Date?
    public var addedAt: Date
    public var lastCheckedAt: Date?
    public var completedAt: Date?
    public var isNotified: Bool
    public var lastError: String?

    public init(
        id: String,
        url: String,
        owner: String,
        repo: String,
        runId: Int64,
        workflowName: String = "Workflow Run",
        displayTitle: String = "",
        branch: String? = nil,
        commitSha: String? = nil,
        actor: String? = nil,
        status: String = "queued",
        conclusion: String? = nil,
        currentJob: String? = nil,
        currentStep: String? = nil,
        failedStep: String? = nil,
        createdAt: Date? = nil,
        runStartedAt: Date? = nil,
        updatedAt: Date? = nil,
        addedAt: Date = Date(),
        lastCheckedAt: Date? = nil,
        completedAt: Date? = nil,
        isNotified: Bool = false,
        lastError: String? = nil
    ) {
        self.id = id
        self.url = url
        self.owner = owner
        self.repo = repo
        self.runId = runId
        self.workflowName = workflowName
        self.displayTitle = displayTitle.isEmpty ? workflowName : displayTitle
        self.branch = branch
        self.commitSha = commitSha
        self.actor = actor
        self.status = status
        self.conclusion = conclusion
        self.currentJob = currentJob
        self.currentStep = currentStep
        self.failedStep = failedStep
        self.createdAt = createdAt
        self.runStartedAt = runStartedAt
        self.updatedAt = updatedAt
        self.addedAt = addedAt
        self.lastCheckedAt = lastCheckedAt
        self.completedAt = completedAt
        self.isNotified = isNotified
        self.lastError = lastError
    }

    public var isCompleted: Bool {
        status == "completed" || conclusion != nil
    }

    public var shortSha: String? {
        guard let commitSha, !commitSha.isEmpty else { return nil }
        return String(commitSha.prefix(7))
    }

    public var repositoryFullName: String {
        "\(owner)/\(repo)"
    }
}

// MARK: - GitHub API Raw JSON Shapes

public struct GHRunPayload: Decodable, Sendable {
    public let id: Int64
    public let name: String?
    public let display_title: String?
    public let status: String?
    public let conclusion: String?
    public let head_branch: String?
    public let head_sha: String?
    public let html_url: String?
    public let created_at: String?
    public let run_started_at: String?
    public let updated_at: String?
    public let actor: GHActorPayload?
    public let triggering_actor: GHActorPayload?

    public struct GHActorPayload: Decodable, Sendable {
        public let login: String?
    }
}

private struct GHJobsPayload: Decodable {
    let total_count: Int?
    let jobs: [GHJobItem]?

    struct GHJobItem: Decodable {
        let id: Int64
        let name: String?
        let status: String?
        let conclusion: String?
        let started_at: String?
        let completed_at: String?
        let steps: [GHStepItem]?
    }

    struct GHStepItem: Decodable {
        let name: String?
        let status: String?
        let conclusion: String?
        let number: Int?
    }
}

// MARK: - Engine

public final class DeploymentTrackerEngine: Sendable {
    public static let shared = DeploymentTrackerEngine()

    private let storageURL: URL = {
        let home = NSHomeDirectory()
        let configDir = URL(fileURLWithPath: "\(home)/.config/ws")
        try? FileManager.default.createDirectory(at: configDir, withIntermediateDirectories: true)
        return configDir.appendingPathComponent("deployments.json")
    }()

    private static func parseDate(_ string: String?) -> Date? {
        guard let string, !string.isEmpty else { return nil }
        let standard = ISO8601DateFormatter()
        standard.formatOptions = [.withInternetDateTime, .withDashSeparatorInDate, .withColonSeparatorInTime]
        if let d = standard.date(from: string) { return d }
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds, .withDashSeparatorInDate, .withColonSeparatorInTime]
        return fractional.date(from: string)
    }

    public init() {}

    // MARK: - Notifications

    public static func postSystemNotification(
        title: String,
        subtitle: String,
        body: String,
        soundName: String = "Glass"
    ) {
        let escape = { (s: String) -> String in
            s.replacingOccurrences(of: "\\", with: "\\\\")
             .replacingOccurrences(of: "\"", with: "\\\"")
        }
        let safeTitle = escape(title)
        let safeSubtitle = escape(subtitle)
        let safeBody = escape(body)
        let appleScript = "display notification \"\(safeBody)\" with title \"\(safeTitle)\" subtitle \"\(safeSubtitle)\" sound name \"\(soundName)\""
        _ = ProcessRunner.run("osascript -e '\(appleScript.replacingOccurrences(of: "'", with: "'\\''"))'")
    }

    public static func notifyDeployment(for run: DeploymentRun) {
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

        postSystemNotification(title: title, subtitle: subtitle, body: body, soundName: soundName)
    }

    // MARK: - URL Parsing

    public static func parseGitHubRunURL(_ input: String) -> (owner: String, repo: String, runId: Int64)? {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        // Match patterns like:
        // https://github.com/Multiplier-Core/customer-integration-service/actions/runs/49233712618
        // or github.com/Multiplier-Core/customer-integration-service/actions/runs/49233712618
        // or Multiplier-Core/customer-integration-service/actions/runs/49233712618
        // and ignore trailing /job/... or ?check_suite_focus=true
        let patterns = [
            #"github\.com[/:]([A-Za-z0-9_.-]+)/([A-Za-z0-9_.-]+)/actions/runs/([0-9]+)"#,
            #"^([A-Za-z0-9_.-]+)/([A-Za-z0-9_.-]+)/actions/runs/([0-9]+)"#
        ]

        for pat in patterns {
            guard let regex = try? NSRegularExpression(pattern: pat, options: [.caseInsensitive]) else { continue }
            let nsStr = trimmed as NSString
            let range = NSRange(location: 0, length: nsStr.length)
            if let match = regex.firstMatch(in: trimmed, options: [], range: range), match.numberOfRanges >= 4 {
                let owner = nsStr.substring(with: match.range(at: 1))
                let repo = nsStr.substring(with: match.range(at: 2))
                let runIdStr = nsStr.substring(with: match.range(at: 3))
                if let runId = Int64(runIdStr) {
                    return (owner, repo, runId)
                }
            }
        }
        return nil
    }

    // MARK: - Persistence

    public func loadRuns() -> [DeploymentRun] {
        guard FileManager.default.fileExists(atPath: storageURL.path),
              let data = try? Data(contentsOf: storageURL) else {
            return []
        }
        do {
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            return try decoder.decode([DeploymentRun].self, from: data)
        } catch {
            return []
        }
    }

    public func saveRuns(_ runs: [DeploymentRun]) {
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            encoder.dateEncodingStrategy = .iso8601
            let data = try encoder.encode(runs)
            try data.write(to: storageURL, options: .atomic)
        } catch {
            // Non-fatal
        }
    }

    // MARK: - GitHub API Query

    public func fetchRunDetails(owner: String, repo: String, runId: Int64) async throws -> (run: GHRunPayload, currentStep: String?, failedStep: String?) {
        let endpoint = "repos/\(owner)/\(repo)/actions/runs/\(runId)"
        let res = ProcessRunner.run("gh api \(endpoint)")
        guard res.exitCode == 0 else {
            let msg = res.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
            if msg.contains("404") || msg.contains("Not Found") {
                throw NSError(domain: "DeploymentTracker", code: 404, userInfo: [NSLocalizedDescriptionKey: "Workflow run not found or access denied"])
            } else if msg.contains("auth") || msg.contains("login") {
                throw NSError(domain: "DeploymentTracker", code: 401, userInfo: [NSLocalizedDescriptionKey: "GitHub CLI authentication required (`gh auth login`)"])
            } else {
                throw NSError(domain: "DeploymentTracker", code: Int(res.exitCode), userInfo: [NSLocalizedDescriptionKey: msg.isEmpty ? "Failed to query GitHub API" : msg])
            }
        }

        guard let data = res.stdout.data(using: .utf8) else {
            throw NSError(domain: "DeploymentTracker", code: -1, userInfo: [NSLocalizedDescriptionKey: "Invalid UTF-8 output from gh api"])
        }

        let run = try JSONDecoder().decode(GHRunPayload.self, from: data)

        // Query jobs to detect current or failed step
        var currentStep: String? = nil
        var failedStep: String? = nil

        let jobsRes = ProcessRunner.run("gh api repos/\(owner)/\(repo)/actions/runs/\(runId)/jobs")
        if jobsRes.exitCode == 0, let jobsData = jobsRes.stdout.data(using: .utf8) {
            if let jobsPayload = try? JSONDecoder().decode(GHJobsPayload.self, from: jobsData),
               let jobs = jobsPayload.jobs {
                // Find failed step if run failed
                if run.conclusion == "failure" || jobs.contains(where: { $0.conclusion == "failure" }) {
                    for job in jobs where job.conclusion == "failure" {
                        if let steps = job.steps, let failed = steps.first(where: { $0.conclusion == "failure" }) {
                            failedStep = "\(job.name ?? "Job"): \(failed.name ?? "Step")"
                            break
                        } else if let jobName = job.name {
                            failedStep = jobName
                            break
                        }
                    }
                }

                // Find currently running job & step
                if run.status == "in_progress" || jobs.contains(where: { $0.status == "in_progress" }) {
                    for job in jobs where job.status == "in_progress" {
                        if let steps = job.steps, let running = steps.first(where: { $0.status == "in_progress" }) {
                            currentStep = "\(job.name ?? "Job"): \(running.name ?? "Step")"
                            break
                        } else if let jobName = job.name {
                            currentStep = jobName
                            break
                        }
                    }
                }
            }
        }

        return (run, currentStep, failedStep)
    }

    public func updateRunRecord(_ existing: DeploymentRun) async -> (updated: DeploymentRun, transitionedToCompleted: Bool) {
        var updated = existing
        updated.lastCheckedAt = Date()

        do {
            let (payload, currentStep, failedStep) = try await fetchRunDetails(
                owner: existing.owner,
                repo: existing.repo,
                runId: existing.runId
            )

            let wasCompleted = existing.isCompleted

            if let name = payload.name, !name.isEmpty {
                updated.workflowName = name
            }
            if let dt = payload.display_title, !dt.isEmpty {
                updated.displayTitle = dt
            }
            if let branch = payload.head_branch {
                updated.branch = branch
            }
            if let sha = payload.head_sha {
                updated.commitSha = sha
            }
            if let actor = payload.triggering_actor?.login ?? payload.actor?.login {
                updated.actor = actor
            }
            if let status = payload.status {
                updated.status = status
            }
            if let conclusion = payload.conclusion {
                updated.conclusion = conclusion
            }
            if let currentStep {
                updated.currentStep = currentStep
            } else if updated.isCompleted {
                updated.currentStep = nil
            }
            if let failedStep {
                updated.failedStep = failedStep
            }
            if let ca = Self.parseDate(payload.created_at) {
                updated.createdAt = ca
            }
            if let rsa = Self.parseDate(payload.run_started_at) {
                updated.runStartedAt = rsa
            }
            if let ua = Self.parseDate(payload.updated_at) {
                updated.updatedAt = ua
            }
            if updated.isCompleted && updated.completedAt == nil {
                updated.completedAt = updated.updatedAt ?? Date()
            }
            updated.lastError = nil

            let nowCompleted = updated.isCompleted
            let transitioned = !wasCompleted && nowCompleted

            return (updated, transitioned)
        } catch {
            updated.lastError = error.localizedDescription
            return (updated, false)
        }
    }
}
