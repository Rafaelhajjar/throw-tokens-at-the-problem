import SwiftUI
import AppKit

struct PrimaryButton: ButtonStyle {
    var orange = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(size: 14, weight: .semibold))
            .frame(maxWidth: .infinity).padding(.vertical, 15)
            .foregroundStyle(.white)
            .background(orange ? Palette.orange : Palette.ink)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

struct CoinStack: View {
    let count: Int
    var body: some View {
        ZStack {
            Ellipse().fill(Palette.ink.opacity(0.07)).frame(width: 180, height: 18).offset(y: 44)
            ForEach(0..<min(count, 12), id: \.self) { i in
                Image(nsImage: coinImage(size: 100)).resizable().frame(width: 76, height: 76)
                    .rotationEffect(.degrees(Double((i * 37) % 70) - 35))
                    .offset(x: count == 1 ? 0 : CGFloat((i * 43) % 145) - 72,
                            y: count == 1 ? 0 : CGFloat((i * 29) % 45) - 12)
                    .shadow(color: .black.opacity(0.10), radius: 2, y: 3)
            }
        }.frame(height: 115).frame(maxWidth: .infinity)
        .animation(.spring(response: 0.4, dampingFraction: 0.65), value: count)
        .accessibilityLabel("\(count) tokens")
    }
}

struct HomeView: View {
    @ObservedObject var model: AppModel
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Image(nsImage: coinImage(size: 28)).accessibilityHidden(true)
                Text("THROW TOKENS").font(.system(size: 11, weight: .heavy, design: .monospaced)).tracking(1.6)
                Spacer()
                Text("v0.1.1").font(.system(size: 10, design: .monospaced)).foregroundStyle(Palette.muted)
            }.padding(.bottom, 24)
            Text("Throw tokens\nat the problem.")
                .font(.system(size: 39, weight: .semibold, design: .serif)).tracking(-1.6).lineSpacing(-2)
            Text("Point at a problem. Fund its downfall.")
                .font(.system(size: 13)).foregroundStyle(Palette.muted).padding(.top, 10)
            CoinStack(count: model.pile.count).padding(.top, 12)
            HStack(alignment: .firstTextBaseline) {
                Text("CHOOSE YOUR AMMUNITION").font(.system(size: 9, weight: .bold, design: .monospaced)).tracking(1.3)
                Spacer()
                Text("1 token = 1,000 AI tokens*").font(.system(size: 9)).foregroundStyle(Palette.muted)
            }.padding(.top, 8).padding(.bottom, 12)
            HStack(spacing: 8) {
                ForEach(Pile.choices) { pile in
                    Button { model.pile = pile } label: {
                        VStack(alignment: .leading, spacing: 5) {
                            Text("\(pile.count)").font(.system(size: 25, weight: .medium, design: .monospaced))
                            Text(pile.title).font(.system(size: 10, weight: .semibold))
                            Text(pile.subtitle).font(.system(size: 8)).foregroundStyle(model.pile == pile ? .white.opacity(0.65) : Palette.muted)
                        }.frame(maxWidth: .infinity, alignment: .leading).padding(12)
                            .foregroundStyle(model.pile == pile ? .white : Palette.ink)
                            .background(model.pile == pile ? Palette.ink : .white.opacity(0.6))
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Palette.line, lineWidth: 1))
                    }.buttonStyle(.plain).accessibilityLabel("\(pile.count) tokens, \(pile.title)")
                }
            }
            HStack {
                Text("\(model.pile.budget.formatted()) AI tokens requested").font(.system(size: 11, weight: .medium, design: .monospaced))
                Spacer()
                Stepper("", value: Binding(get: { model.pile.count }, set: { newCount in
                    model.pile = Pile.choices.first(where: { choice in choice.count == newCount }) ?? Pile(count: newCount, title: "Custom pile", subtitle: "Your call")
                }), in: 1...100).labelsHidden().accessibilityLabel("Number of tokens")
            }.padding(.vertical, 15)
            Button { model.onArm?() } label: {
                HStack { Image(systemName: "scope"); Text("Pick a problem"); Spacer(); Text("↗").font(.system(size: 18)) }.padding(.horizontal, 18)
            }.buttonStyle(PrimaryButton())
            Text("Your cursor becomes a token. Click anywhere.\nReview the target before sending it to Codex.")
                .font(.system(size: 11)).foregroundStyle(Palette.muted).lineSpacing(3).padding(.top, 11)
            if !model.error.isEmpty {
                Text(model.error).font(.system(size: 11)).foregroundStyle(Palette.orange).padding(.top, 10)
                Button("Open Screen Recording settings") {
                    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!)
                }.font(.system(size: 10)).padding(.top, 5)
                HStack {
                    Button("Restart app") { model.onRestart?() }
                    Button("Show this app in Finder") { NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL]) }
                }.font(.system(size: 10)).padding(.top, 7)
            }
            Spacer(minLength: 14)
            Rectangle().fill(Palette.line).frame(height: 1)
            HStack {
                Button("Try a sample") { model.onDemo?() }.buttonStyle(.plain)
                Spacer()
                Circle().fill(model.cli == nil ? Palette.orange : Color(red: 0.35, green: 0.53, blue: 0.33)).frame(width: 5, height: 5)
                Text(model.cli == nil ? "CLI not found" : "Codex CLI found")
                Button { model.onQuit?() } label: { Image(systemName: "power") }.buttonStyle(.plain).help("Quit Throw Tokens")
            }.font(.system(size: 10)).foregroundStyle(Palette.muted).padding(.top, 13)
            Text("* Effort target, not a spending cap. Actual usage can exceed it.")
                .font(.system(size: 9)).foregroundStyle(Palette.muted).padding(.top, 10)
        }.padding(28).frame(width: 430, height: model.error.isEmpty ? 690 : 850)
            .foregroundStyle(Palette.ink).background(Palette.paper).preferredColorScheme(.light)
    }
}

struct TargetPreview: View {
    let target: TargetContext
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Image(systemName: "viewfinder")
                Text(target.isDemo ? "SAMPLE TARGET" : "CAPTURED TARGET").tracking(1.2)
                Spacer()
                Text(target.app).lineLimit(1).foregroundStyle(Palette.muted)
            }.font(.system(size: 10, weight: .semibold, design: .monospaced))
            if let url = target.imageURL, let image = NSImage(contentsOf: url) {
                Image(nsImage: image).resizable().aspectRatio(target.imageRect.size, contentMode: .fit)
                    .overlay {
                        GeometryReader { geo in
                            Circle().stroke(Palette.orange, lineWidth: 2).background(Circle().fill(Palette.orange.opacity(0.2)))
                                .frame(width: 22, height: 22)
                                .overlay(Circle().fill(Palette.orange).frame(width: 5, height: 5))
                                .position(x: geo.size.width * target.localPoint.x / max(target.imageRect.width, 1),
                                          y: geo.size.height * target.localPoint.y / max(target.imageRect.height, 1))
                        }
                    }.clipShape(RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Palette.line))
            }
            Text(target.window.isEmpty ? "The orange marker is where you clicked." : target.window)
                .font(.system(size: 11)).foregroundStyle(Palette.muted).lineLimit(2)
            DisclosureGroup("Captured text & element details") {
                ScrollView {
                    Text(target.element + "\n\n" + target.text).font(.system(size: 11, design: .monospaced))
                        .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                }.frame(height: 120).padding(.top, 8)
            }.font(.system(size: 11)).tint(Palette.ink)
        }
    }
}

struct ReviewView: View {
    @ObservedObject var model: AppModel
    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Problem, meet tokens.").font(.system(size: 32, weight: .medium, design: .serif)).tracking(-1)
                    Text("A little context. A questionable amount of optimism.").font(.system(size: 12)).foregroundStyle(Palette.muted)
                }
                Spacer()
                HStack(spacing: 8) {
                    Image(nsImage: coinImage(size: 32))
                    Text("× \(model.pile.count)").font(.system(size: 20, weight: .semibold, design: .monospaced))
                }.padding(12).background(.white.opacity(0.65)).clipShape(Capsule())
            }
            Rectangle().fill(Palette.line).frame(height: 1)
            HStack(alignment: .top, spacing: 30) {
                if let target = model.target {
                    VStack(alignment: .leading, spacing: 15) {
                        TargetPreview(target: target)
                        Toggle("Include screenshot", isOn: $model.sendImage).font(.system(size: 11))
                        Toggle("Include captured text", isOn: $model.sendText).font(.system(size: 11))
                        Text("Only the checked context is sent when you press Send.\nCrops and run logs are saved locally in Application Support.")
                            .font(.system(size: 10)).foregroundStyle(Palette.muted).lineSpacing(3)
                    }.frame(maxWidth: .infinity)
                }
                Rectangle().fill(Palette.line).frame(width: 1)
                VStack(alignment: .leading, spacing: 15) {
                    Text("WHAT NEEDS DOING?").font(.system(size: 10, weight: .bold, design: .monospaced)).tracking(1.2)
                    ZStack(alignment: .topLeading) {
                        TextEditor(text: $model.instruction).font(.system(size: 13)).scrollContentBackground(.hidden).padding(7)
                        if model.instruction.isEmpty {
                            Text("Let Codex infer it, or add a hint…\ne.g. Fix this error in my project.")
                                .font(.system(size: 13)).foregroundStyle(Palette.muted.opacity(0.8))
                                .padding(12).allowsHitTesting(false)
                        }
                    }.frame(height: 108).background(.white).clipShape(RoundedRectangle(cornerRadius: 10))
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Palette.line))
                        .accessibilityLabel("Task instructions")
                    Picker("Mode", selection: $model.mode) {
                        Text("Explain").tag("Explain")
                        Text("Do the work").tag("Do the work")
                    }.pickerStyle(.segmented)
                    Text(model.mode == "Explain" ? "Read and explain the target." : "Create or edit files in the working folder.")
                        .font(.system(size: 11)).foregroundStyle(Palette.muted)
                    Button { model.chooseFolder() } label: {
                        HStack {
                            Image(systemName: "folder")
                            VStack(alignment: .leading, spacing: 3) {
                                Text(model.folder?.lastPathComponent ?? "A fresh folder for this throw").font(.system(size: 11, weight: .medium))
                                Text(model.folder?.path ?? "Choose a project folder to work on existing files")
                                    .font(.system(size: 9)).foregroundStyle(Palette.muted).lineLimit(2)
                            }
                            Spacer(); Image(systemName: "chevron.right")
                        }.padding(12).background(.white.opacity(0.65)).clipShape(RoundedRectangle(cornerRadius: 10))
                    }.buttonStyle(.plain)
                    if model.folder != nil {
                        Button("Use a fresh folder instead") { model.folder = nil }.font(.system(size: 10)).buttonStyle(.plain).foregroundStyle(Palette.muted)
                    }
                    HStack(alignment: .top) {
                        Image(systemName: "sparkle").foregroundStyle(Palette.orange)
                        Text("\(model.pile.budget.formatted()) tokens requested · \(model.pile.effort) reasoning\nA soft effort target. Actual usage is reported afterward.")
                            .font(.system(size: 10)).foregroundStyle(Palette.muted).lineSpacing(4)
                    }
                    if !model.error.isEmpty { Text(model.error).font(.system(size: 11)).foregroundStyle(Palette.orange).textSelection(.enabled) }
                    Button { model.run() } label: {
                        HStack { Text("Send to Codex"); Image(systemName: "arrow.up.right") }
                    }.buttonStyle(PrimaryButton(orange: true)).disabled(model.cli == nil)
                    HStack {
                        Button("Copy prompt") { model.copyPrompt() }
                        Spacer()
                        Button("Retarget") { model.onArm?() }
                    }.font(.system(size: 11)).buttonStyle(.plain).foregroundStyle(Palette.muted)
                    if model.status == "Prompt copied." { Text(model.status).font(.system(size: 10)).foregroundStyle(Palette.muted) }
                    if model.cli == nil { Text("Install Codex CLI and run codex login to enable sending.").font(.system(size: 11)).foregroundStyle(Palette.orange) }
                }.frame(width: 340)
            }
            Spacer(minLength: 0)
            HStack {
                Text("THROW TOKENS AT THE PROBLEM").tracking(1.5)
                Spacer()
                Button("New throw") { model.onHome?() }.buttonStyle(.plain)
            }.font(.system(size: 9, weight: .medium, design: .monospaced)).foregroundStyle(Palette.muted)
        }.padding(32)
    }
}

struct ResultView: View {
    @ObservedObject var model: AppModel
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack {
                VStack(alignment: .leading, spacing: 7) {
                    Text(model.phase == "running" ? "Tokens at work." : model.error.isEmpty ? "Something got solved." : "A bump in the throw.")
                        .font(.system(size: 32, weight: .medium, design: .serif)).tracking(-1)
                    Text(model.phase == "running" ? model.status : "\(model.pile.count) tokens thrown · \(model.pile.budget.formatted()) AI tokens requested")
                        .font(.system(size: 11)).foregroundStyle(Palette.muted).lineLimit(2)
                }
                Spacer()
                if model.phase == "running" { ProgressView().controlSize(.small) }
                else { Image(nsImage: coinImage(size: 48)) }
            }
            if let usage = model.usage {
                HStack(spacing: 25) {
                    stat("ACTUAL TOTAL", usage.total.formatted())
                    stat("INPUT", usage.input.formatted())
                    stat("CACHED INPUT", usage.cached.formatted())
                    stat("OUTPUT", usage.output.formatted())
                }.padding(18).frame(maxWidth: .infinity, alignment: .leading)
                    .background(.white.opacity(0.7)).clipShape(RoundedRectangle(cornerRadius: 12))
            }
            if !model.error.isEmpty {
                Text(model.error).font(.system(size: 12)).foregroundStyle(Palette.orange).textSelection(.enabled)
            }
            ScrollView {
                Text(model.result.isEmpty ? (model.phase == "running" ? "Codex is inspecting the target. Its answer will appear here." : "No answer returned. Check the run logs for details.") : model.result)
                    .font(.system(size: 14)).lineSpacing(6).textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .topLeading).padding(22)
            }.background(.white).clipShape(RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(Palette.line))
            HStack(spacing: 20) {
                if model.phase == "running" { Button("Stop") { model.cancel() } }
                else {
                    Button("Throw again") { model.onHome?() }
                    Button("Refine task") { model.phase = "review" }
                }
                Button("Copy answer") {
                    NSPasteboard.general.clearContents(); NSPasteboard.general.setString(model.result, forType: .string)
                }.disabled(model.result.isEmpty)
                Spacer()
                Button("Open run folder") { if let url = model.jobURL { NSWorkspace.shared.open(url) } }
            }.font(.system(size: 12))
        }.padding(32)
    }
    func stat(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label).font(.system(size: 9, design: .monospaced)).foregroundStyle(Palette.muted)
            Text(value).font(.system(size: 21, weight: .medium, design: .monospaced))
        }
    }
}

struct WorkView: View {
    @ObservedObject var model: AppModel
    var body: some View {
        Group {
            if model.phase == "review" { ReviewView(model: model) }
            else { ResultView(model: model) }
        }.frame(minWidth: 900, minHeight: 650).foregroundStyle(Palette.ink)
            .background(Palette.paper).preferredColorScheme(.light)
    }
}
