import Foundation

enum ISO8601Flex {
    static func parse(_ raw: String) -> Date? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let separator = text.firstIndex(where: { $0 == "T" || $0 == "t" }) else {
            return nil
        }
        let datePart = text[..<separator]
        let rest = text[text.index(after: separator)...]
        guard let timezoneStart = timezoneIndex(in: rest) else { return nil }
        let timePart = rest[..<timezoneStart]
        let timezone = rest[timezoneStart...]

        let dateBits = datePart.split(separator: "-", omittingEmptySubsequences: false)
        guard dateBits.count == 3,
              let year = Int(dateBits[0]),
              let month = Int(dateBits[1]),
              let day = Int(dateBits[2]),
              (1...12).contains(month),
              (1...31).contains(day) else {
            return nil
        }

        let timeBits = timePart.split(separator: ":", omittingEmptySubsequences: false)
        guard timeBits.count == 3,
              let hour = Int(timeBits[0]),
              let minute = Int(timeBits[1]),
              (0...23).contains(hour),
              (0...59).contains(minute) else {
            return nil
        }
        let secondField = String(timeBits[2])
        let secondBits = secondField.split(separator: ".", omittingEmptySubsequences: false)
        guard let second = Int(secondBits[0]), (0...60).contains(second) else { return nil }
        var fraction = 0.0
        if secondBits.count > 1 {
            let digits = String(secondBits[1])
            guard !digits.isEmpty, digits.allSatisfy(\.isNumber), let value = Double("0." + digits) else {
                return nil
            }
            fraction = value
        }

        let offset: Int
        if timezone == "Z" || timezone == "z" {
            offset = 0
        } else {
            guard let sign = timezone.first, sign == "+" || sign == "-" else { return nil }
            let body = timezone.dropFirst().replacingOccurrences(of: ":", with: "")
            guard body.count == 4, let hours = Int(body.prefix(2)), let minutes = Int(body.suffix(2)),
                  (0...23).contains(hours), (0...59).contains(minutes) else {
                return nil
            }
            let magnitude = hours * 3600 + minutes * 60
            offset = sign == "-" ? -magnitude : magnitude
        }

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? calendar.timeZone
        var components = DateComponents()
        components.calendar = calendar
        components.timeZone = calendar.timeZone
        components.year = year
        components.month = month
        components.day = day
        components.hour = hour
        components.minute = minute
        components.second = second
        guard let date = calendar.date(from: components) else { return nil }
        return date.addingTimeInterval(fraction - Double(offset))
    }

    static func format(_ date: Date) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? calendar.timeZone
        let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        let year = parts.year ?? 1970
        let month = parts.month ?? 1
        let day = parts.day ?? 1
        let hour = parts.hour ?? 0
        let minute = parts.minute ?? 0
        let second = parts.second ?? 0
        return String(format: "%04d-%02d-%02dT%02d:%02d:%02dZ", year, month, day, hour, minute, second)
    }

    private static func timezoneIndex(in rest: Substring) -> String.Index? {
        var offset = 0
        for index in rest.indices {
            let character = rest[index]
            if character == "Z" || character == "z" || ((character == "+" || character == "-") && offset >= 8) {
                return index
            }
            offset += 1
        }
        return nil
    }
}
