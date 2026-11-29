import SwiftUI

struct StudentProfileSheet: View {
    @ObservedObject var profileManager = StudentProfileManager.shared
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let p = profileManager.profile

        VStack(alignment: .leading, spacing: 16) {
            // Header
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Student Competitor Learning Profile")
                        .font(.title2).fontWeight(.bold)
                    Text("Real-time telemetry on discipline mastery, weaknesses, and strengths")
                        .font(.caption).foregroundColor(.secondary)
                }
                Spacer()
                
                Button(role: .destructive, action: {
                    ScoreEngine.shared.clearAllHistory()
                }) {
                    Label("Clear Scores", systemImage: "trash")
                }
                .buttonStyle(.bordered)
                .tint(.red)
                .help("Reset all accuracy, attempts, and mastery history")

                Button("Done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }

            Divider()

            // Key Metrics Overview
            HStack(spacing: 14) {
                MetricCard(
                    title: "OVERALL ACCURACY",
                    value: String(format: "%.1f%%", p.overallAccuracy),
                    subtitle: "\(p.totalCorrect) of \(p.totalQuestionsAttempted) correct",
                    color: p.overallAccuracy >= 70 ? .green : .blue
                )

                MetricCard(
                    title: "CURRENT STREAK",
                    value: "\(p.streakCurrent) 🔥",
                    subtitle: "Best streak: \(p.streakBest)",
                    color: .orange
                )

                MetricCard(
                    title: "TOPICS ASSESSED",
                    value: "\(p.topicStats.count)",
                    subtitle: "Across all DOE disciplines",
                    color: .purple
                )
            }

            // Weak Topics Warning Section
            if !p.weakTopics.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundColor(.red)
                        Text("IDENTIFIED WEAK AREAS (PRIORITY DRILL)")
                            .font(.caption).fontWeight(.bold).foregroundColor(.red)
                    }

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(p.weakTopics) { weak in
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(weak.subtopic).fontWeight(.semibold).font(.subheadline)
                                    Text(weak.discipline).font(.caption2).foregroundColor(.secondary)
                                    HStack {
                                        Text(String(format: "%.0f%% accuracy", weak.accuracyPercentage))
                                            .font(.caption).fontWeight(.bold).foregroundColor(.red)
                                        Text("• \(weak.wrong) wrong").font(.caption2).foregroundColor(.secondary)
                                    }
                                }
                                .padding(10)
                                .background(Color.red.opacity(0.12))
                                .cornerRadius(8)
                                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.red.opacity(0.3), lineWidth: 1))
                            }
                        }
                    }
                }
                .padding(10)
                .background(Color(NSColor.controlBackgroundColor))
                .cornerRadius(8)
            }

            Text("DETAILED TOPIC BREAKDOWN & MASTERY").font(.caption).fontWeight(.bold).foregroundColor(.secondary)

            // Topic Breakdown Table / List
            if p.topicStats.isEmpty {
                VStack(spacing: 8) {
                    Spacer()
                    Image(systemName: "chart.bar.xaxis")
                        .font(.system(size: 36))
                        .foregroundColor(.secondary)
                    Text("No question attempts recorded yet.")
                        .font(.subheadline).foregroundColor(.secondary)
                    Text("Draw questions and answer them to build your personalized mastery map.")
                        .font(.caption2).foregroundColor(.secondary)
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(spacing: 8) {
                        ForEach(Array(p.topicStats.values.sorted { $0.discipline < $1.discipline }), id: \.id) { topic in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack {
                                        Text(topic.discipline)
                                            .font(.caption2).fontWeight(.bold)
                                            .padding(.horizontal, 6).padding(.vertical, 2)
                                            .background(Color.blue.opacity(0.15))
                                            .foregroundColor(.blue)
                                            .cornerRadius(4)
                                        Text(topic.subtopic)
                                            .font(.subheadline).fontWeight(.semibold)
                                    }
                                    Text("\(topic.attempts) attempts • \(topic.correct) correct • \(topic.wrong) wrong")
                                        .font(.caption2).foregroundColor(.secondary)
                                }

                                Spacer()

                                // Mastery Level Indicator (0-5)
                                HStack(spacing: 4) {
                                    ForEach(1...5, id: \.self) { lvl in
                                        Circle()
                                            .fill(lvl <= topic.masteryLevel ? Color.green : Color.secondary.opacity(0.3))
                                            .frame(width: 8, height: 8)
                                    }
                                }
                                .padding(.horizontal, 8)

                                // Accuracy Pill
                                Text(String(format: "%.0f%%", topic.accuracyPercentage))
                                    .font(.subheadline).fontWeight(.bold)
                                    .padding(.horizontal, 10).padding(.vertical, 4)
                                    .background(topic.accuracyPercentage >= 70 ? Color.green.opacity(0.2) : Color.red.opacity(0.2))
                                    .foregroundColor(topic.accuracyPercentage >= 70 ? .green : .red)
                                    .cornerRadius(6)
                                    .frame(width: 60)
                            }
                            .padding(10)
                            .background(Color(NSColor.controlBackgroundColor).opacity(0.6))
                            .cornerRadius(6)
                        }
                    }
                }
            }

            Divider()

            HStack {
                Button("Reset Profile Data") {
                    profileManager.resetProfile()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                Spacer()
            }
        }
        .padding(20)
        .frame(minWidth: 780, minHeight: 560)
    }
}

struct MetricCard: View {
    let title: String
    let value: String
    let subtitle: String
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption2).fontWeight(.bold).foregroundColor(.secondary)
            Text(value).font(.system(size: 24, weight: .bold)).foregroundColor(color)
            Text(subtitle).font(.caption2).foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Color(NSColor.controlBackgroundColor))
        .cornerRadius(8)
    }
}
