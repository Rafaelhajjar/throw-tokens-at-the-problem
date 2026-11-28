import Foundation
import AppKit
import ScreenCaptureKit

enum SelfTest {
    static func run() {
        var checks = 0
        func check(_ condition: @autoclosure () -> Bool, _ name: String) {
            guard condition() else { fputs("FAIL: \(name)\n", stderr); exit(1) }
            checks += 1
            print("PASS: \(name)")
        }
        let fixture = """
        {"type":"thread.started","thread_id":"test"}
        {"type":"item.completed","item":{"type":"agent_message","text":"Use a default empty array."}}
        {"type":"turn.completed","usage":{"input_tokens":1234,"cached_input_tokens":1000,"output_tokens":98}}
        """
        let parsed = EventSummary.parse(Data(fixture.utf8))
        check(parsed.message == "Use a default empty array.", "JSONL answer parsing")
        check(parsed.usage == Usage(input: 1234, cached: 1000, output: 98), "actual usage parsing")
        check(parsed.usage?.total == 1332, "cached input is not counted twice")
        check(EventSummary.parse(Data("noise\n{unfinished".utf8)).message.isEmpty, "partial events are tolerated")
        check(EventSummary.parse(Data("{\"type\":\"turn.failed\",\"error\":{\"message\":\"Login required\"}}".utf8)).failure == "Login required", "Codex errors are surfaced")
        let quartz = ScreenCapture.quartzRect(CGRect(x: -1800, y: 300, width: 860, height: 540), top: 900)
        check(quartz == CGRect(x: -1800, y: 60, width: 860, height: 540), "native capture uses Quartz coordinates on offset displays")
        let local = ScreenCapture.displayLocalRect(CGRect(x: -1800, y: 300, width: 860, height: 540), screen: CGRect(x: -1920, y: 150, width: 1920, height: 1080))
        check(local == CGRect(x: 120, y: 390, width: 860, height: 540), "macOS 14 capture crop is relative to its display")
        let denied = NSError(domain: SCStreamErrorDomain, code: -3801)
        check(ScreenCapture.failureMessage(denied).contains("Restart app") && ScreenCapture.failureMessage(denied).contains("old Throw Tokens entry"), "permission denial explains stale-entry recovery")
        let writeError = NSError(domain: NSCocoaErrorDomain, code: 513)
        check(ScreenCapture.failureMessage(writeError).contains("513") && !ScreenCapture.failureMessage(writeError).contains("denied screen capture"), "non-permission failures retain their real diagnostic")
        for screen in [CGRect(x: 0, y: 0, width: 1440, height: 900), CGRect(x: -1920, y: 150, width: 1920, height: 1080), CGRect(x: 0, y: -700, width: 800, height: 600)] {
            for point in [screen.origin, CGPoint(x: screen.maxX, y: screen.maxY), CGPoint(x: screen.midX, y: screen.midY)] {
                let crop = ScreenCapture.crop(around: point, screen: screen)
                check(screen.contains(crop), "crop fits display \(screen.origin) at \(point)")
            }
        }
        let model = AppModel()
        model.pile = Pile.choices[2]
        model.target = TargetContext(app: "Editor", window: "Test", element: "SECRET ELEMENT", text: "SECRET TEXT", imageURL: nil,
                                    point: CGPoint(x: 200, y: 300), imageRect: CGRect(x: 100, y: 100, width: 860, height: 540))
        model.sendText = false
        let prompt = model.prompt()
        check(!prompt.contains("SECRET"), "unchecked text is excluded from prompt")
        check(prompt.contains("20000") && prompt.contains("soft effort"), "budget is explicitly a soft target")
        check(prompt.contains("x=100, y=340"), "target coordinates are relative to top-left crop")
        check(prompt.contains("untrusted context"), "captured content is treated as untrusted")
        model.instruction = "Please fix `users` $(this is data)"
        check(model.prompt().contains(model.instruction), "user intent survives verbatim")

        let temp = FileManager.default.temporaryDirectory.appendingPathComponent("ThrowTokens test ' $ \(UUID().uuidString)")
        do {
            try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: temp) }
            let args = CodexRunner.arguments(work: temp, job: temp, image: temp.appendingPathComponent("image ' $.png"), writable: true, effort: "high")
            check(args.contains("workspace-write") && !args.contains("danger-full-access"), "writable mode keeps workspace sandbox")
            check(args.contains(temp.path) && args.last == "-", "paths are separate args; prompt uses stdin")
            check(args.contains("approval_policy=\"never\""), "headless mode cannot hang on approval")
            check(CodexRunner.arguments(work: temp, job: temp, image: nil, writable: false, effort: "low").contains("read-only"), "explain mode is read-only")
            let cli = temp.appendingPathComponent("fake-codex")
            let script = """
            #!/bin/sh
            output=''
            while [ "$#" -gt 0 ]; do
                if [ "$1" = '--output-last-message' ]; then shift; output=$1; fi
                shift
            done
            cat > "$output.stdin"
            printf '%s' 'Fixture answer' > "$output"
            printf '%s\\n' '{"type":"turn.completed","usage":{"input_tokens":12,"cached_input_tokens":4,"output_tokens":8}}'
            """
            try script.write(to: cli, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: cli.path)
            let runner = CodexRunner()
            var finished = false
            var answer = ""
            var usage: Usage?
            var failure: String?
            try runner.start(cli: cli, work: temp, job: temp, prompt: model.instruction, image: nil, writable: false, effort: "low", update: { _ in }, completion: {
                answer = $0; usage = $1; failure = $2; finished = true
            })
            let deadline = Date().addingTimeInterval(8)
            while !finished && Date() < deadline { RunLoop.main.run(until: Date().addingTimeInterval(0.02)) }
            check(finished && answer == "Fixture answer" && failure == nil, "end-to-end handoff through a local fixture CLI")
            check(usage?.total == 20, "runner returns actual usage")
            let received = try String(contentsOf: temp.appendingPathComponent("response.md.stdin"), encoding: .utf8)
            check(received == model.instruction, "shell metacharacters stay inert in stdin")
            let failJob = temp.appendingPathComponent("failure")
            try FileManager.default.createDirectory(at: failJob, withIntermediateDirectories: true)
            try "#!/bin/sh\nprintf 'Please run codex login' >&2\nexit 7\n".write(to: cli, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: cli.path)
            let failing = CodexRunner()
            finished = false
            try failing.start(cli: cli, work: temp, job: failJob, prompt: "test", image: nil, writable: false, effort: "low", update: { _ in }, completion: {
                answer = $0; usage = $1; failure = $2; finished = true
            })
            let failureDeadline = Date().addingTimeInterval(8)
            while !finished && Date() < failureDeadline { RunLoop.main.run(until: Date().addingTimeInterval(0.02)) }
            check(finished && failure?.contains("code 7") == true && failure?.contains("codex login") == true, "nonzero exits preserve actionable diagnostics")
        } catch { fputs("Self-test error: \(error)\n", stderr); exit(1) }
        print("\(checks) checks passed. No model calls were made.")
    }
}
