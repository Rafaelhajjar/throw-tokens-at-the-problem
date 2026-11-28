import Foundation

final class CodexRunner {
    private var process: Process?
    private var timer: Timer?
    private var cancelled = false
    private var startedAt = Date()
    private var timedOut = false

    static func findCLI() -> URL? {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let candidates = [home + "/.local/bin/codex", "/opt/homebrew/bin/codex", "/usr/local/bin/codex",
                          "/Applications/Codex.app/Contents/Resources/codex"]
            + (ProcessInfo.processInfo.environment["PATH"] ?? "").split(separator: ":").map { "\($0)/codex" }
        return candidates.first(where: { FileManager.default.isExecutableFile(atPath: $0) }).map(URL.init(fileURLWithPath:))
    }

    static func arguments(work: URL, job: URL, image: URL?, writable: Bool, effort: String) -> [String] {
        var args = ["exec", "--json", "--color", "never", "--skip-git-repo-check",
                    "--sandbox", writable ? "workspace-write" : "read-only",
                    "-c", "approval_policy=\"never\"", "-c", "model_reasoning_effort=\"\(effort)\"",
                    "-C", work.path, "--output-last-message", job.appendingPathComponent("response.md").path]
        if let image { args += ["--image", image.path] }
        return args + ["-"]
    }

    func start(cli: URL, work: URL, job: URL, prompt: String, image: URL?, writable: Bool, effort: String,
               update: @escaping (EventSummary) -> Void,
               completion: @escaping (String, Usage?, String?) -> Void) throws {
        let events = job.appendingPathComponent("events.jsonl")
        let errors = job.appendingPathComponent("diagnostics.log")
        FileManager.default.createFile(atPath: events.path, contents: nil)
        FileManager.default.createFile(atPath: errors.path, contents: nil)
        let out = try FileHandle(forWritingTo: events)
        let err = try FileHandle(forWritingTo: errors)
        let input = Pipe()
        let p = Process()
        p.executableURL = cli
        p.arguments = Self.arguments(work: work, job: job, image: image, writable: writable, effort: effort)
        p.currentDirectoryURL = work
        var env = ProcessInfo.processInfo.environment
        env["PATH"] = [cli.deletingLastPathComponent().path, "/opt/homebrew/bin", "/usr/local/bin", "/usr/bin", "/bin"].joined(separator: ":") + ":" + (env["PATH"] ?? "")
        p.environment = env
        p.standardInput = input
        p.standardOutput = out
        p.standardError = err
        p.terminationHandler = { [weak self] proc in
            DispatchQueue.main.async {
                guard let self else { return }
                self.timer?.invalidate()
                self.timer = nil
                try? out.close()
                try? err.close()
                let summary = EventSummary.parse((try? Data(contentsOf: events)) ?? Data())
                let response = (try? String(contentsOf: job.appendingPathComponent("response.md"), encoding: .utf8)) ?? summary.message
                var failure = summary.failure
                if self.timedOut { failure = "Stopped after 15 minutes. Partial results and logs were saved." }
                else if self.cancelled { failure = "Stopped by you. Partial results and logs were saved." }
                else if proc.terminationStatus != 0 {
                    let diagnostic = (try? String(contentsOf: errors, encoding: .utf8)) ?? ""
                    failure = failure ?? "Codex exited with code \(proc.terminationStatus). \(String(diagnostic.suffix(1800)))"
                } else if response.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    failure = failure ?? "Codex exited without an answer. Open the saved logs for details."
                }
                completion(response, summary.usage, failure)
                self.process = nil
            }
        }
        process = p
        startedAt = Date()
        do { try p.run() }
        catch { try? out.close(); try? err.close(); process = nil; throw error }
        // Write after launch; the prompt is data, never interpolated into a shell command.
        DispatchQueue.global(qos: .userInitiated).async {
            try? input.fileHandleForWriting.write(contentsOf: Data(prompt.utf8))
            try? input.fileHandleForWriting.close()
        }
        timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            guard let self else { return }
            if let data = try? Data(contentsOf: events) { update(EventSummary.parse(data)) }
            if Date().timeIntervalSince(self.startedAt) > 900, !self.timedOut {
                self.timedOut = true
                self.stop()
            }
        }
    }
    func cancel() { cancelled = true; stop() }
    private func stop() {
        guard let p = process, p.isRunning else { return }
        p.terminate()
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak p] in
            if let p, p.isRunning { kill(p.processIdentifier, SIGKILL) }
        }
    }
}
