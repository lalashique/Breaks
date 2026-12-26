//
//  DailyNoteDocument.swift
//  Breaks
//
//  Adds lines under a heading of a Markdown note. It works on bytes and only
//  ever inserts, so everything already in the note stays exactly as it was.
//

import Foundation

struct NoteHeading: Equatable {
    let level: Int
    let title: String

    /// Accepts "## Focus" as well as plain "Focus", which becomes level 2.
    init(_ text: String) {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let marks = clean.prefix { $0 == "#" }.count
        level = marks == 0 ? 2 : min(marks, 6)
        title = String(clean.dropFirst(marks)).nilIfBlank?.trimmingCharacters(in: .whitespaces) ?? "Focus"
    }

    /// Reads a line of a note; nil when it is not a heading.
    init?(line: String) {
        guard line.prefix(while: { $0 == " " }).count <= 3 else { return nil }
        let clean = line.trimmingCharacters(in: .whitespaces)
        let marks = clean.prefix { $0 == "#" }.count
        guard (1...6).contains(marks) else { return nil }
        let rest = clean.dropFirst(marks)
        guard rest.isEmpty || rest.first == " " || rest.first == "\t" else { return nil }
        level = marks
        // "## Focus ##" is the same heading as "## Focus".
        var words = rest.split(whereSeparator: { $0 == " " || $0 == "\t" })
        if let last = words.last, last.allSatisfy({ $0 == "#" }) { words.removeLast() }
        title = words.joined(separator: " ")
    }

    var markdown: String { String(repeating: "#", count: level) + " " + title }

    func matches(_ other: NoteHeading) -> Bool {
        level == other.level && title.caseInsensitiveCompare(other.title) == .orderedSame
    }
}

struct DailyNoteDocument {
    enum Problem: Error { case notUTF8 }

    private struct Line {
        let text: String
        /// Offset of the first byte after this line and its line break.
        let end: Int
        let hasBreak: Bool
        var isBlank: Bool { text.trimmingCharacters(in: .whitespaces).isEmpty }
        var isDivider: Bool {
            let marks = text.filter { $0 != " " && $0 != "\t" }
            guard marks.count >= 3, let first = marks.first, "-*_".contains(first) else { return false }
            return marks.allSatisfy { $0 == first }
        }
    }

    private let data: Data
    private let lines: [Line]
    private let lineBreak: String

    init(data: Data) throws {
        guard String(data: data, encoding: .utf8) != nil else { throw Problem.notUTF8 }
        self.data = Data(data)
        var lines: [Line] = []
        var start = 0
        let bytes = [UInt8](data)
        func add(upTo stop: Int, next: Int) {
            var slice = bytes[start..<stop]
            if slice.last == 0x0D { slice.removeLast() }
            if start == 0, slice.starts(with: [0xEF, 0xBB, 0xBF]) { slice = slice.dropFirst(3) }
            lines.append(Line(text: String(decoding: slice, as: UTF8.self), end: next, hasBreak: next > stop))
            start = next
        }
        for (index, byte) in bytes.enumerated() where byte == 0x0A { add(upTo: index, next: index + 1) }
        if start < bytes.count { add(upTo: bytes.count, next: bytes.count) }
        self.lines = lines
        lineBreak = data.range(of: Data([0x0D, 0x0A])) != nil ? "\r\n" : "\n"
    }

    /// Returns the note with `newLines` at the end of the heading's own text,
    /// or nil when they are all there already.
    func adding(_ newLines: [String], under heading: NoteHeading) -> Data? {
        guard let section = section(of: heading) else {
            var text = ""
            if let last = lines.last {
                if !last.hasBreak { text += lineBreak }
                if !last.isBlank { text += lineBreak }
            }
            return data + Data((text + block([heading.markdown] + newLines)).utf8)
        }
        let present = Set(lines[section].map { $0.text.trimmingCharacters(in: .whitespaces) })
        let missing = newLines.filter { !present.contains($0) }
        guard !missing.isEmpty else { return nil }

        // Skip blank lines and dividers that separate this section from the next.
        let anchor = lines[section].last { !$0.isBlank && !$0.isDivider } ?? lines[section.lowerBound]
        let text = (anchor.hasBreak ? "" : lineBreak) + block(missing)
        return data[..<anchor.end] + Data(text.utf8) + data[anchor.end...]
    }

    private func block(_ lines: [String]) -> String {
        lines.map { $0 + lineBreak }.joined()
    }

    /// The heading line and the text up to the next heading of any level.
    private func section(of heading: NoteHeading) -> Range<Int>? {
        var found: Int?
        var fence: String?
        for index in bodyStart..<lines.count {
            let text = lines[index].text
            if let open = fence {
                let clean = text.trimmingCharacters(in: .whitespaces)
                if clean.hasPrefix(open), clean.allSatisfy({ $0 == open.first }) { fence = nil }
                continue
            }
            if let open = Self.fenceMark(text) {
                fence = open
                continue
            }
            if let candidate = NoteHeading(line: text) {
                if let found { return found..<index }
                if candidate.matches(heading) { found = index }
            } else if let start = found, index - 1 > start, isUnderlinedHeading(at: index) {
                return start..<(index - 1)
            }
        }
        return found.map { $0..<lines.count }
    }

    /// First line after the YAML properties, if the note has any.
    private var bodyStart: Int {
        guard lines.first?.text.trimmingCharacters(in: .whitespaces) == "---",
              let close = lines.dropFirst().firstIndex(where: { $0.text.trimmingCharacters(in: .whitespaces) == "---" })
        else { return 0 }
        return close + 1
    }

    private static func fenceMark(_ text: String) -> String? {
        let clean = text.trimmingCharacters(in: .whitespaces)
        for mark in ["`", "~"] as [Character] {
            let run = clean.prefix { $0 == mark }
            // An inline code span can also start with three backticks.
            if run.count >= 3, !(mark == "`" && clean.dropFirst(run.count).contains("`")) { return String(run) }
        }
        return nil
    }

    /// "Title" with a row of "---" or "===" right below it.
    private func isUnderlinedHeading(at index: Int) -> Bool {
        let mark = lines[index].text.trimmingCharacters(in: .whitespaces)
        guard let first = mark.first, first == "-" || first == "=", mark.count >= 2,
              mark.allSatisfy({ $0 == first }) else { return false }
        let above = lines[index - 1].text.trimmingCharacters(in: .whitespaces)
        guard let start = above.first else { return false }
        let isList = above.hasPrefix("- ") || above.hasPrefix("* ") || above.hasPrefix("+ ")
            || above.range(of: #"^\d+[.)] "#, options: .regularExpression) != nil
        return !isList && !">|`~".contains(start)
    }
}
