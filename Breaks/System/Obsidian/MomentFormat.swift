//
//  MomentFormat.swift
//  Breaks
//
//  Formats dates with the moment.js patterns Obsidian uses for note names.
//  Month and day names are English.
//

import Foundation

struct MomentFormat {
    let pattern: String

    // Longest first, so "MMMM" is not read as "MM" twice.
    private static let tokens = [
        "YYYY", "YY", "MMMM", "MMM", "MM", "Mo", "M", "DDDD", "DDD", "Do", "DD", "D",
        "dddd", "ddd", "dd", "do", "d", "E", "e", "GGGG", "GG", "gggg", "gg",
        "WW", "Wo", "W", "ww", "wo", "w", "Q", "HH", "H", "hh", "h", "mm", "m", "ss", "s", "A", "a"
    ]

    func string(from date: Date) -> String {
        var result = ""
        var rest = Substring(pattern)
        while let first = rest.first {
            if first == "[", let close = rest.firstIndex(of: "]") {
                result += rest[rest.index(after: rest.startIndex)..<close]
                rest = rest[rest.index(after: close)...]
            } else if let token = Self.tokens.first(where: { rest.hasPrefix($0) }) {
                result += Self.value(of: token, for: date)
                rest = rest.dropFirst(token.count)
            } else {
                result.append(first)
                rest = rest.dropFirst()
            }
        }
        return result
    }

    private static func value(of token: String, for date: Date) -> String {
        let calendar = Calendar(identifier: .gregorian)
        let iso = Calendar(identifier: .iso8601)
        // moment's English locale: weeks start on Sunday, week 1 holds January 1.
        var english = calendar
        english.firstWeekday = 1
        english.minimumDaysInFirstWeek = 1
        let part = calendar.dateComponents([.year, .month, .day, .weekday, .hour, .minute, .second], from: date)
        let month = part.month!, day = part.day!, weekday = part.weekday! - 1, hour = part.hour!
        let hour12 = hour % 12 == 0 ? 12 : hour % 12
        let names = DateFormatter()
        names.locale = Locale(identifier: "en_US_POSIX")
        names.calendar = calendar

        switch token {
        case "YYYY": return pad(part.year!, 4)
        case "YY": return pad(part.year! % 100, 2)
        case "MMMM": return names.monthSymbols[month - 1]
        case "MMM": return names.shortMonthSymbols[month - 1]
        case "MM": return pad(month, 2)
        case "Mo": return ordinal(month)
        case "M": return String(month)
        case "DDDD": return pad(calendar.ordinality(of: .day, in: .year, for: date)!, 3)
        case "DDD": return String(calendar.ordinality(of: .day, in: .year, for: date)!)
        case "Do": return ordinal(day)
        case "DD": return pad(day, 2)
        case "D": return String(day)
        case "dddd": return names.weekdaySymbols[weekday]
        case "ddd": return names.shortWeekdaySymbols[weekday]
        case "dd": return String(names.shortWeekdaySymbols[weekday].prefix(2))
        case "do": return ordinal(weekday)
        case "d", "e": return String(weekday)
        case "E": return String(weekday == 0 ? 7 : weekday)
        case "GGGG": return pad(iso.component(.yearForWeekOfYear, from: date), 4)
        case "GG": return pad(iso.component(.yearForWeekOfYear, from: date) % 100, 2)
        case "gggg": return pad(english.component(.yearForWeekOfYear, from: date), 4)
        case "gg": return pad(english.component(.yearForWeekOfYear, from: date) % 100, 2)
        case "WW": return pad(iso.component(.weekOfYear, from: date), 2)
        case "Wo": return ordinal(iso.component(.weekOfYear, from: date))
        case "W": return String(iso.component(.weekOfYear, from: date))
        case "ww": return pad(english.component(.weekOfYear, from: date), 2)
        case "wo": return ordinal(english.component(.weekOfYear, from: date))
        case "w": return String(english.component(.weekOfYear, from: date))
        case "Q": return String((month - 1) / 3 + 1)
        case "HH": return pad(hour, 2)
        case "H": return String(hour)
        case "hh": return pad(hour12, 2)
        case "h": return String(hour12)
        case "mm": return pad(part.minute!, 2)
        case "m": return String(part.minute!)
        case "ss": return pad(part.second!, 2)
        case "s": return String(part.second!)
        case "A": return hour < 12 ? "AM" : "PM"
        case "a": return hour < 12 ? "am" : "pm"
        default: return token
        }
    }

    private static func pad(_ value: Int, _ width: Int) -> String {
        String(format: "%0\(width)d", value)
    }

    private static func ordinal(_ value: Int) -> String {
        if (11...13).contains(value % 100) { return "\(value)th" }
        switch value % 10 {
        case 1: return "\(value)st"
        case 2: return "\(value)nd"
        case 3: return "\(value)rd"
        default: return "\(value)th"
        }
    }
}
