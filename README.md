# Throw Tokens at the Problem

A native macOS menu-bar prototype: turn your cursor into a token, throw a pile at something on screen, and hand the target to Codex.

## Try it

Download the Mac app from [Releases](https://github.com/Rafaelhajjar/throw-tokens-at-the-problem/releases/latest), unzip it, and open **Throw Tokens.app**. It adds **Throw Tokens** to the menu bar. If you already have the local build, the app is beside this source folder.

1. Choose one token, a handful, the whole bag, or use the stepper for 1–100.
2. Click **Pick a problem**, then click the thing you want help with. Escape cancels targeting. The targeting click is intercepted, so it does not also press the button beneath it.
3. Watch the coins land. Review the cropped screenshot, orange target marker, and extracted text.
4. Add a hint or leave the task for Codex to infer. Choose **Explain** or **Do the work**. Select a project folder if existing files need work; otherwise the app uses a fresh folder.
5. Click **Send to Codex**. The answer and actual token usage appear in the app. **Open run folder** reveals the saved files.

**Try a sample** runs the cursor, animation, and review flow with a built-in JavaScript error. It needs no Screen Recording permission. Sending the sample still makes a real Codex call.

## Setup

- macOS 14 or newer; this build is for Apple Silicon.
- Codex CLI installed and signed in through `codex login`. The app searches `~/.local/bin`, Homebrew, `/usr/local/bin`, the Codex app bundle, and PATH. It reuses the CLI's authentication and model configuration.
- Real screen targets need **System Settings → Privacy & Security → Screen Recording** (sometimes named **Screen & System Audio Recording**) permission for Throw Tokens. If macOS requests a restart, quit the app from its power button or right-click menu-bar menu, then reopen it.
- Version 0.1.1 uses ScreenCaptureKit inside the app, rather than a screenshot subprocess, and no longer blocks targeting on the legacy permission preflight. If permission is enabled but capture is denied, use **Restart app** in the error card. If the grant still refers to an older local build, remove that Throw Tokens entry and add the exact app shown by **Show this app in Finder**, then restart. No permission databases are reset by the app.
- Accessibility is optional. When available, it adds the clicked element's description and focused-window title. OCR and the screenshot work without it.

## What a token means

One visual token requests about 1,000 AI tokens of effort. Presets request 1,000 / 5,000 / 20,000 and low / medium / high reasoning. **These are soft preferences, not hard usage or monetary caps.** Input context, images, reasoning, the CLI configuration, and tool results can push actual usage above the request. Cached input is a subset of input; the total display adds input and output without counting cached input twice.

The first live sample returned a JavaScript diagnosis and usage successfully. It reported 67,519 total tokens (67,012 input, including 57,600 cached, and 507 output), illustrating why the requested pile must not be treated as a spending cap. No files were changed in that run.

## How it works

SwiftUI and AppKit provide the menu bar, token cursor, per-display targeting overlays, and throw animation. The app captures an 860 × 540 point crop around the click, bounded to its display, then uses Apple's Vision OCR locally. A review card lets you exclude the image or captured text before sending.

ScreenCaptureKit captures directly under the app's identity. macOS 15.2+ uses a global crop; macOS 14 uses a display filter and a display-relative crop. Apple documents both [the native screenshot API](https://developer.apple.com/documentation/screencapturekit/scscreenshotmanager/captureimage(contentfilter:configuration:completionhandler:)) and [why ad hoc builds can lose privacy grants across versions](https://developer.apple.com/documentation/technotes/tn3127-inside-code-signing-requirements).

The handoff uses `Process` with separate arguments and prompt data on stdin:

```text
codex exec --json --color never --skip-git-repo-check
  --sandbox read-only|workspace-write
  -c approval_policy="never"
  -c model_reasoning_effort="low|medium|high"
  -C WORKING_FOLDER --output-last-message RESPONSE_FILE
  [--image TARGET_IMAGE] -
```

Explain uses a read-only sandbox. Do the work permits writes in the chosen working folder. The app does not drive the source app's UI; it gives Codex a screenshot, extracted context, and access to the selected folder. Existing CLI configuration and tools still apply. The prompt tells Codex to treat captured content as untrusted and to avoid external actions based on inferred intent.

Captures, prompts, event streams, diagnostics, responses, and fresh working folders are stored at:

```text
~/Library/Application Support/ThrowTokens/Throws/<timestamp-id>/
```

Nothing is sent until **Send to Codex**. There is no background capture. Runs can be stopped, and a 15-minute timeout preserves partial results. This is a local development build with an ad hoc signature, not a notarized distribution release.

## Build and verify

Clone the source and build:

```sh
git clone https://github.com/Rafaelhajjar/throw-tokens-at-the-problem.git
cd throw-tokens-at-the-problem
./scripts/build.sh
```

The script builds the app beside the source folder, signs it locally, and runs the self-tests. To put compiler artifacts elsewhere, set `THROWTOKENS_BUILD_DIR` to an absolute directory. Set `THROWTOKENS_SIGNING_IDENTITY` to an available Apple Development or Developer ID identity to keep the signing identity consistent between builds. The current machine has no such identity, so this remains an ad hoc development build; changed binaries can require a fresh permission grant.

31 checks cover JSON event parsing, actual usage, failures, crop geometry including negative display coordinates, native capture coordinate conversion, stale-permission recovery messages, target-point conversion, context exclusion, sandbox arguments, literal prompt handling, and a full subprocess round trip through a local fixture CLI. Tests make no model calls. The native launcher and sample-to-review flow were also checked visually; a live sample Codex response was observed in the app. Real desktop capture remains dependent on the macOS permission grant.

Official integration reference: [Codex non-interactive mode](https://learn.chatgpt.com/docs/non-interactive-mode).

Version 0.1.1 live verification (November 24, 2026): quit the running 0.1.0 process, launched 0.1.1, used **Pick a problem** in real capture mode, clicked a screen point, and confirmed the native screenshot and target marker reached **CAPTURED TARGET** review. The existing Screen Recording grant worked after relaunch; no permission setting or database was changed. No Codex request was sent during this capture test.
