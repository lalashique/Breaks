//
//  FlowBudget.swift
//  Breaks
//
//  Break time earned by count-up (flow) sessions. Unused time carries over
//  within a day and expires at midnight.
//

import Foundation

struct FlowBudget: Codable, Equatable {
    private(set) var seconds: Int = 0
    private(set) var day: Date

    init(now: Date) {
        day = Calendar.current.startOfDay(for: now)
    }

    /// Break seconds earned by `focusSeconds`, at one per `focusPerBreak`.
    static func earned(focusSeconds: Int, focusPerBreak: Int) -> Int {
        max(0, focusSeconds) / max(1, focusPerBreak)
    }

    func available(now: Date) -> Int {
        Calendar.current.isDate(day, inSameDayAs: now) ? seconds : 0
    }

    mutating func deposit(_ amount: Int, now: Date) {
        seconds = available(now: now) + max(0, amount)
        day = Calendar.current.startOfDay(for: now)
    }

    mutating func withdrawAll(now: Date) -> Int {
        let amount = available(now: now)
        self = FlowBudget(now: now)
        return amount
    }
}
