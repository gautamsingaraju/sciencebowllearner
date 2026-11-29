import SwiftUI

enum ActiveSheet: Identifiable {
    case settings
    case profile
    case logs

    var id: Int {
        hashValue
    }
}

struct ContentView: View {
    var onReturnHome: (() -> Void)? = nil
    @StateObject private var vm = TutorViewModel()
    @ObservedObject private var llm = LocalLLMManager.shared
    @ObservedObject private var voice = VoiceInputManager.shared
    @ObservedObject private var profileManager = StudentProfileManager.shared
    
    @State private var activeSheet: ActiveSheet? = nil

    var body: some View {
        NavigationSplitView {
            // Sidebar Controls - fully scrollable so controls never get clipped on smaller windows
            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: 14) {
                    // Header with Home, Profile & Settings navigation
                    HStack(spacing: 8) {
                        if let onHome = onReturnHome {
                            Button(action: onHome) {
                                Image(systemName: "chevron.left.circle.fill")
                                    .font(.system(size: 20))
                                    .foregroundColor(.secondary)
                            }
                            .buttonStyle(.plain)
                            .help("Return to Welcome Screen")
                        }

                        Image(systemName: "atom")
                            .font(.system(size: 22))
                            .foregroundColor(.blue)

                        VStack(alignment: .leading) {
                            Text("Science Bowl")
                                .font(.headline)
                            Text("12,018 Questions • Socratic")
                                .font(.caption2)
                                .foregroundColor(.secondary)
                        }

                        Spacer()

                        // Student Profile Analytics Button
                        Button(action: {
                            vm.speech.stop()
                            activeSheet = .profile
                        }) {
                            Image(systemName: "person.crop.circle.badge.checkmark")
                                .font(.system(size: 16))
                                .foregroundColor(.blue)
                                .frame(width: 24, height: 24)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help("View Student Learning Profile & Weaknesses")

                        // Settings Button (Models, Audio, Pacing)
                        Button(action: {
                            vm.speech.stop()
                            vm.voice.stopRecordingWithoutSubmit()
                            activeSheet = .settings
                        }) {
                            Image(systemName: "gearshape.fill")
                                .font(.system(size: 16))
                                .foregroundColor(.secondary)
                                .frame(width: 24, height: 24)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help("Open Settings (Models, VRAM, Audio)")

                        // Live Logs Button
                        Button(action: {
                            activeSheet = .logs
                        }) {
                            Image(systemName: "doc.text.magnifyingglass")
                                .font(.system(size: 16))
                                .foregroundColor(.secondary)
                                .frame(width: 24, height: 24)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help("View Live Logs")
                    }
                    .padding(.bottom, 4)

                    // Score Engine Live Score Card & Reset Button
                    HStack(spacing: 8) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("COMPETITION SCORE")
                                .font(.caption2).fontWeight(.bold).foregroundColor(.secondary)
                            HStack(spacing: 6) {
                                Text("\(vm.scoreEngine.snapshot.sessionScore) pts")
                                    .font(.headline).fontWeight(.bold).foregroundColor(.blue)
                                Text("• Streak: \(vm.scoreEngine.snapshot.currentStreak) 🔥")
                                    .font(.caption).foregroundColor(.orange)
                            }
                        }
                        Spacer()
                        Button(action: { vm.scoreEngine.resetSessionScore() }) {
                            Image(systemName: "arrow.counterclockwise")
                                .font(.caption)
                        }
                        .buttonStyle(.bordered)
                        .help("Reset Session Score")
                    }
                    .padding(8)
                    .background(Color(NSColor.controlBackgroundColor))
                    .cornerRadius(6)

                    // Drill Mode Selector
                    VStack(alignment: .leading, spacing: 4) {
                        Text("PRACTICE MODE").font(.caption).fontWeight(.bold).foregroundColor(.secondary)
                        Picker("Practice Mode", selection: $vm.drillMode) {
                            ForEach(DrillMode.allCases) { mode in
                                Label(mode.rawValue, systemImage: mode.icon).tag(mode)
                            }
                        }
                        .pickerStyle(.menu)
                    }

                    // Quick Profile Badge in Sidebar
                    Button(action: {
                        vm.speech.stop()
                        activeSheet = .profile
                    }) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("STUDENT MASTERY")
                                    .font(.caption2).fontWeight(.bold).foregroundColor(.secondary)
                                Text("\(profileManager.profile.totalCorrect)/\(profileManager.profile.totalQuestionsAttempted) correct (\(String(format: "%.0f%%", profileManager.profile.overallAccuracy)))")
                                    .font(.caption).fontWeight(.semibold)
                            }
                            Spacer()
                            if !profileManager.profile.weakTopics.isEmpty {
                                Text("\(profileManager.profile.weakTopics.count) weak")
                                    .font(.caption2).fontWeight(.bold)
                                    .padding(.horizontal, 6).padding(.vertical, 2)
                                    .background(Color.red.opacity(0.2))
                                    .foregroundColor(.red)
                                    .cornerRadius(4)
                            }
                            Image(systemName: "chevron.right")
                                .font(.caption2).foregroundColor(.secondary)
                        }
                        .padding(8)
                        .background(Color(NSColor.controlBackgroundColor).opacity(0.8))
                        .cornerRadius(6)
                    }
                    .buttonStyle(.plain)

                    Divider()

                    // Discipline Filter
                    VStack(alignment: .leading, spacing: 4) {
                        Text("DISCIPLINE").font(.caption).fontWeight(.bold).foregroundColor(.secondary)
                        Picker("Discipline", selection: $vm.selectedDiscipline) {
                            ForEach(vm.quizEngine.repository.disciplines, id: \.self) { (disc: String) in
                                Text(disc).tag(disc)
                            }
                        }
                        .pickerStyle(.menu)
                    }

                    // Subtopic Filter
                    VStack(alignment: .leading, spacing: 4) {
                        Text("TOPIC AREA").font(.caption).fontWeight(.bold).foregroundColor(.secondary)
                        Picker("Topic", selection: $vm.selectedSubtopic) {
                            Text("All Topics").tag("")
                            if let subs = vm.quizEngine.repository.subtopicsByDiscipline[vm.selectedDiscipline] {
                                ForEach(subs, id: \.self) { (sub: String) in
                                    Text(sub).tag(sub)
                                }
                            }
                        }
                        .pickerStyle(.menu)
                    }

                    // Tier Filter
                    VStack(alignment: .leading, spacing: 4) {
                        Text("ROUND TIER").font(.caption).fontWeight(.bold).foregroundColor(.secondary)
                        Picker("Tier", selection: $vm.selectedTier) {
                            Text("All Rounds").tag("")
                            Text("Rounds 1–5 (Prelims)").tag("Rd_1-5")
                            Text("Rounds 6–10 (Elimination)").tag("Rd_6-10")
                            Text("Rounds 11–15 (Finals)").tag("Rd_11-15")
                        }
                        .pickerStyle(.menu)
                    }

                    HStack(spacing: 8) {
                        Button(action: { vm.drawNewQuestion() }) {
                            Label("Draw Question", systemImage: "bolt.fill")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(vm.isPaused)

                        Button(action: { vm.togglePause() }) {
                            Label(vm.isPaused ? "Resume" : "Pause", systemImage: vm.isPaused ? "play.fill" : "pause.fill")
                        }
                        .buttonStyle(.bordered)
                        .tint(vm.isPaused ? .green : .secondary)
                        .help(vm.isPaused ? "Resume Quiz Session" : "Pause Quiz Session")

                        Button(action: { vm.buzzIn() }) {
                            Label("BUZZ", systemImage: "bell.badge.fill")
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.orange)
                        .disabled(vm.isPaused)
                        .help("Buzz in (Shortcut: Spacebar)")
                    }

                    Divider()

                    // Audio Reader Settings
                    VStack(alignment: .leading, spacing: 6) {
                        Text("AUDIO (KOKORO-82M)").font(.caption).fontWeight(.bold).foregroundColor(.secondary)
                        Toggle("Read Aloud (Stem & Choices)", isOn: $vm.autoReadAloud)
                        Text(vm.speech.kokoroStatus)
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }

                    Spacer(minLength: 20)
                }
                .padding()
            }
            .frame(minWidth: 280, maxWidth: 320)
        } detail: {
            // Main Content Area
            VStack(spacing: 0) {
                // Question Card View
                if let q = vm.currentQuestion {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text(q.discipline)
                                .font(.caption).fontWeight(.semibold)
                                .padding(.horizontal, 8).padding(.vertical, 4)
                                .background(Color.blue.opacity(0.15))
                                .cornerRadius(4)
                            Text(q.type.uppercased())
                                .font(.caption).fontWeight(.semibold)
                                .padding(.horizontal, 8).padding(.vertical, 4)
                                .background(Color.secondary.opacity(0.15))
                                .cornerRadius(4)
                            Text(q.format)
                                .font(.caption).foregroundColor(.secondary)
                            Spacer()
                            Button(action: { vm.togglePause() }) {
                                Label(vm.isPaused ? "Resume" : "Pause", systemImage: vm.isPaused ? "play.fill" : "pause.fill")
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            .tint(vm.isPaused ? .green : .secondary)
                            .help(vm.isPaused ? "Resume current session" : "Pause current session")

                            Button(action: { vm.speech.speak(text: q.spokenText) }) {
                                Label("Read Question & Choices", systemImage: "speaker.wave.3.fill")
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            .disabled(vm.isPaused)

                            Button(action: {
                                vm.speech.stop()
                                vm.voice.stopRecordingWithoutSubmit()
                                activeSheet = .settings
                            }) {
                                Image(systemName: "gearshape.fill")
                                    .font(.caption)
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            .help("Open Settings (Models, VRAM, Audio)")
                        }

                        HStack {
                            Text(q.stem)
                                .font(.system(size: 16, weight: .medium))
                                .lineSpacing(4)
                                .textSelection(.enabled)
                            Spacer()
                            Button(action: {
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString(q.stem, forType: .string)
                            }) {
                                Image(systemName: "doc.on.doc")
                                    .foregroundColor(.secondary)
                            }
                            .buttonStyle(.plain)
                            .help("Copy Question Stem")
                        }

                        if !q.choices.isEmpty {
                            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                                ForEach(["W", "X", "Y", "Z"], id: \.self) { key in
                                    if let val = q.choices[key] {
                                        Button(action: { vm.submitAnswer("\(key)) \(val)") }) {
                                            HStack {
                                                Text("\(key))").fontWeight(.bold)
                                                Text(val).lineLimit(2)
                                                Spacer()
                                                Text("[\(key)]").font(.caption2).foregroundColor(.secondary)
                                            }
                                            .padding(8)
                                            .background(Color(NSColor.controlBackgroundColor))
                                            .cornerRadius(6)
                                        }
                                        .buttonStyle(.plain)
                                        .keyboardShortcut(KeyEquivalent(key.lowercased().first!), modifiers: [])
                                        .disabled(vm.isPaused)
                                    }
                                }
                            }
                        }
                    }
                    .padding()
                    .background(Color(NSColor.windowBackgroundColor))
                    .overlay(Divider(), alignment: .bottom)
                }

                // Socratic Chat Transcript
                VStack(spacing: 0) {
                    HStack {
                        Text("SOCRATIC DIALOGUE")
                            .font(.caption2).fontWeight(.bold).foregroundColor(.secondary)
                        Spacer()
                        if !vm.chatMessages.isEmpty {
                            Button(action: {
                                let fullTranscript = vm.chatMessages.map { msg in
                                    let roleName: String
                                    switch msg.role {
                                    case .user: roleName = "STUDENT"
                                    case .assistant: roleName = "TUTOR"
                                    case .system: roleName = "SYSTEM"
                                    }
                                    return "[\(roleName)] \(msg.text)"
                                }.joined(separator: "\n\n")

                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString(fullTranscript, forType: .string)
                            }) {
                                Label("Copy Full Transcript", systemImage: "doc.on.doc.fill")
                                    .font(.caption)
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            .help("Copy entire conversation transcript to clipboard")
                        }
                    }
                    .padding(.horizontal)
                    .padding(.top, 6)

                    ScrollViewReader { proxy in
                        ScrollView {
                            LazyVStack(alignment: .leading, spacing: 10) {
                                ForEach(vm.chatMessages) { msg in
                                    HStack {
                                        if msg.role == .user {
                                            Spacer()
                                            Text(msg.text)
                                                .padding(10)
                                                .background(Color.blue)
                                                .foregroundColor(.white)
                                                .cornerRadius(10)
                                                .frame(maxWidth: 450, alignment: .trailing)
                                        } else if msg.role == .system {
                                            Spacer()
                                            Text(msg.text)
                                                .font(.caption).fontWeight(.bold)
                                                .padding(6)
                                                .background(Color.orange.opacity(0.2))
                                                .foregroundColor(.orange)
                                                .cornerRadius(6)
                                            Spacer()
                                        } else {
                                            HStack(alignment: .top) {
                                                Text(msg.text)
                                                    .padding(10)
                                                    .background(Color(NSColor.controlBackgroundColor))
                                                    .foregroundColor(.primary)
                                                    .cornerRadius(10)
                                                    .textSelection(.enabled)
                                                    .frame(maxWidth: 550, alignment: .leading)
                                                
                                                Button(action: {
                                                    NSPasteboard.general.clearContents()
                                                    NSPasteboard.general.setString(msg.text, forType: .string)
                                                }) {
                                                    Image(systemName: "doc.on.doc")
                                                        .font(.caption)
                                                        .foregroundColor(.secondary)
                                                }
                                                .buttonStyle(.plain)
                                                .help("Copy Message")
                                            }
                                            Spacer()
                                        }
                                    }
                                    .id(msg.id)
                                }
                            }
                            .padding()
                        }
                        .onChange(of: vm.chatMessages.count) {
                            if let last = vm.chatMessages.last {
                                proxy.scrollTo(last.id, anchor: .bottom)
                            }
                        }
                    }
                }

                Divider()

                // Response Bar (Text, Voice Dictation, and Keyboard Shortcuts)
                HStack(spacing: 8) {
                    let promptText = vm.isPaused ? "Session paused (Click Resume to speak or type)..." : (voice.isRecording ? (voice.recognizedText.isEmpty ? "🎙️ Listening... (Speak your answer)" : "🎙️ Spoken: \"\(voice.recognizedText)\"") : "Type your reasoning or answer (or press W, X, Y, Z)...")
                    TextField(promptText, text: $vm.currentInput)
                        .textFieldStyle(.roundedBorder)
                        .disabled(vm.isPaused)
                        .onSubmit {
                            vm.submitAnswer(vm.currentInput)
                        }

                    // Voice Dictation Button
                    Button(action: {
                        voice.toggleRecording { transcribedText in
                            vm.submitAnswer(transcribedText)
                        }
                    }) {
                        Image(systemName: voice.isRecording ? "waveform.circle.fill" : "mic.fill")
                            .foregroundColor(voice.isRecording ? .red : .primary)
                    }
                    .buttonStyle(.bordered)
                    .disabled(vm.isPaused)
                    .help("Voice input: speak your answer")

                    Button("Send") {
                        vm.submitAnswer(vm.currentInput)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(vm.isPaused || vm.isGenerating || vm.currentInput.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                .padding()
            }
        }
        .sheet(item: $activeSheet) { sheet in
            switch sheet {
            case .settings:
                SettingsSheet()
            case .profile:
                StudentProfileSheet()
            case .logs:
                LogViewerSheet()
            }
        }
        .frame(minWidth: 800, idealWidth: 1050, maxWidth: .infinity, minHeight: 550, idealHeight: 720, maxHeight: .infinity)
    }
}
