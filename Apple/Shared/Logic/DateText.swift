import Foundation
import Synchronization

/// Dates in a fixed format, with each formatter made once: a DateFormatter costs about a
/// millisecond to make, and Home and the lists format dates on every render.
enum DateText {
    private nonisolated static let formatters = Mutex<[String: DateFormatter]>([:])

    /// `date` as `format` says, on the Gregorian calendar, where the student is unless `timeZone`
    /// says otherwise.
    nonisolated static func string(
        _ date: Date, _ format: String, locale: String = "en_US_POSIX", timeZone: TimeZone = .current
    ) -> String {
        let key = "\(format)|\(locale)|\(timeZone.identifier)"
        return formatters.withLock { formatters in
            if let formatter = formatters[key] { return formatter.string(from: date) }
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: locale)
            formatter.calendar = Calendar(identifier: .gregorian)
            formatter.timeZone = timeZone
            formatter.dateFormat = format
            formatters[key] = formatter
            return formatter.string(from: date)
        }
    }
}
