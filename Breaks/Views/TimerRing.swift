//
//  TimerRing.swift
//  Breaks
//
//  Circular progress ring and break suggestion pill.
//

import SwiftUI

// MARK: - Timer Ring

struct TimerRing: View {
    @ObservedObject var timer: BreakTimer
    @ObservedObject var clock: TickClock
    let accentColor: Color

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.white.opacity(0.08), lineWidth: 3)
            Circle()
                .trim(from: 0, to: progress)
                .stroke(accentColor, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.spring(response: 0.6, dampingFraction: 0.85), value: progress)
            VStack(spacing: 6) {
                Image(systemName: timer.mode.icon)
                    .font(.system(size: 15))
                    .foregroundStyle(.secondary)
                    .frame(height: 20)
                Text(timer.formatted(clock.remaining))
                    .font(.system(size: 52, weight: .semibold))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .padding(.horizontal, 16)
                    .contentTransition(.numericText(countsDown: timer.mode != .flow))
                    .animation(.snappy(duration: 0.25), value: clock.remaining)
                Text(statusLabel)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(timer.isRunning ? accentColor : .secondary)
                    .textCase(.uppercase)
                    .tracking(2.4)
                    .animation(.easeInOut(duration: 0.3), value: timer.isRunning)
            }
        }
        .frame(width: 204, height: 204)
    }

    private var statusLabel: String {
        if timer.isRunning { return timer.isFlowBreak ? "Break" : timer.mode.phaseLabel }
        return timer.mode == .flow && timer.remaining > 0 ? "Paused" : "Ready"
    }

    private var progress: Double {
        // Flow has no end, so the ring fills once per hour.
        if timer.mode == .flow { return Double(clock.remaining % 3600) / 3600 }
        // Fraction left: the ring starts full and drains as the phase runs.
        guard timer.duration > 0 else { return 0 }
        return min(1, max(0, Double(clock.remaining) / Double(timer.duration)))
    }
}

// MARK: - Flow Budget

/// Break time earned so far. Observes the clock so only this row updates.
struct FlowBudgetView: View {
    @ObservedObject var timer: BreakTimer
    @ObservedObject var clock: TickClock

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "cup.and.saucer")
            Text("\(timer.formatted(timer.flowBreakSeconds(elapsed: clock.remaining))) break earned")
                .monospacedDigit()
        }
        .font(.caption2)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Capsule().fill(Color.white.opacity(0.06)))
        .contextMenu {
            Button("Clear saved break time") { timer.clearFlowBudget() }
        }
        .help("Right-click to clear saved break time")
    }
}

/// Finishes the flow session and starts the earned break.
struct FlowBreakButton: View {
    @ObservedObject var timer: BreakTimer
    @ObservedObject var clock: TickClock

    var body: some View {
        let hasBreak = timer.flowBreakSeconds(elapsed: clock.remaining) >= BreakTimer.minimumFlowSeconds
        let canFinish = clock.remaining >= BreakTimer.minimumFlowSeconds
        Button { timer.takeFlowBreak() } label: {
            Image(systemName: hasBreak || !canFinish ? "cup.and.saucer" : "checkmark")
        }
        .disabled(!hasBreak && !canFinish)
        .opacity(hasBreak || canFinish ? 1 : 0.4)
        .help(hasBreak || !canFinish ? "Take the earned break" : "Finish session")
        .accessibilityLabel(hasBreak || !canFinish ? "Take the earned break" : "Finish session")
        .buttonStyle(RoundIconButtonStyle())
    }
}

// MARK: - Break Suggestion

struct BreakSuggestionView: View {
    let mode: BreakTimer.Mode
    @ObservedObject var library: BreakSuggestionLibrary
    @State private var seed: Int = Int.random(in: 0..<1000)

    private var current: BreakSuggestion? {
        library.suggestion(for: mode, seed: seed)
    }

    var body: some View {
        Button {
            seed &+= 1
        } label: {
            HStack(spacing: 6) {
                Image(systemName: current?.symbol ?? "sparkles")
                    .font(.caption2)
                Text(current?.text ?? "Take a moment")
                    .font(.caption2)
            }
            .foregroundStyle(.secondary)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                Capsule()
                    .fill(Color.secondary.opacity(0.10))
            )
        }
        .buttonStyle(.plain)
        .help("Click for another suggestion")
        .onChange(of: mode) { _ in
            seed = Int.random(in: 0..<1000)
        }
    }
}
