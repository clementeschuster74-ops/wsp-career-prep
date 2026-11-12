import Foundation
import Testing
import UserNotifications
@testable import WSPPrep

/// The daily reminder and the streak moments (native only): when a reminder fires, what it says,
/// what is saved on the device, and which moment follows a day's first practice.
struct DailyReminderTests {
    private static let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()

    /// 2026-10-<day> at <hour>:<minute> UTC.
    private static func at(_ day: Int, _ hour: Int = 0, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 10, day: day, hour: hour, minute: minute))!
    }

    private static func key(_ day: Int) -> String { "2026-10-\(String(format: "%02d", day))" }

    private static let evening = DailyReminder.defaultMinutes

    private static func fires(_ practiced: [Int], since: Int = 1, now: Date) -> [Date] {
        DailyReminder.fireDates(
            practiced: Set(practiced.map(key)), minutes: evening, since: Self.at(since), now: now, calendar: calendar
        )
    }

    // MARK: Fire dates

    @Test func practicedYesterdayRemindsTodayAndTheNextTwoDays() {
        #expect(Self.fires([14], now: Self.at(15, 10)) == [Self.at(15, 19), Self.at(16, 19), Self.at(17, 19)])
    }

    @Test func todayIsSkippedOnceItsTimeHasPassed() {
        #expect(Self.fires([14], now: Self.at(15, 20)) == [Self.at(16, 19), Self.at(17, 19)])
        #expect(Self.fires([14], now: Self.at(15, 19)) == [Self.at(16, 19), Self.at(17, 19)])
    }

    @Test func practicedTodayRemindsOnlyTheNextThreeDays() {
        #expect(Self.fires([15], now: Self.at(15, 10)) == [Self.at(16, 19), Self.at(17, 19), Self.at(18, 19)])
    }

    @Test func itPausesThreeDaysAfterTheLastPractice() {
        #expect(Self.fires([12], now: Self.at(15, 10)) == [Self.at(15, 19)])
        #expect(Self.fires([11], now: Self.at(15, 10)).isEmpty)
        // Back in the next day after practicing.
        #expect(Self.fires([11, 15], now: Self.at(15, 10)) == [Self.at(16, 19), Self.at(17, 19), Self.at(18, 19)])
    }

    @Test func neverPracticedCountsFromTheDayItWasTurnedOn() {
        #expect(Self.fires([], since: 15, now: Self.at(15, 10)) == [Self.at(15, 19), Self.at(16, 19), Self.at(17, 19)])
        #expect(Self.fires([], since: 13, now: Self.at(15, 10)) == [Self.at(15, 19)])
        #expect(Self.fires([], since: 12, now: Self.at(15, 10)).isEmpty)
    }

    @Test func turningItOnAgainStartsTheCountAgain() {
        #expect(Self.fires([2], since: 15, now: Self.at(15, 10)) == [Self.at(15, 19), Self.at(16, 19), Self.at(17, 19)])
    }

    @Test func theTimeFollowsTheSetting() {
        let dates = DailyReminder.fireDates(
            practiced: [Self.key(14)], minutes: 7 * 60 + 30, since: Self.at(1), now: Self.at(15, 6), calendar: Self.calendar
        )
        #expect(dates.first == Self.at(15, 7, 30))
    }

    @Test func daysAcrossAMonthEndAreNotConfused() {
        let practiced: Set<String> = ["2026-10-31"]
        let dates = DailyReminder.fireDates(
            practiced: practiced, minutes: Self.evening, since: Self.at(1), now: Self.at(31, 21), calendar: Self.calendar
        )
        let next = Self.calendar.date(from: DateComponents(year: 2026, month: 11, day: 1, hour: 19))!
        #expect(dates.first == next)
        #expect(dates.count == 3)
    }

    // MARK: Words

    @Test func aLiveStreakSaysHowLongAndWhatIsNext() {
        let words = DailyReminder.copy(
            on: Self.at(15, 19), practiced: Set([12, 13, 14].map(Self.key)), next: "Tell me about yourself", calendar: Self.calendar
        )
        #expect(words.title == "Practice today to keep your streak")
        #expect(words.body == "3 days in a row. Up next: Tell me about yourself.")
    }

    @Test func oneDayIsSingular() {
        let words = DailyReminder.copy(on: Self.at(15, 19), practiced: [Self.key(14)], next: nil, calendar: Self.calendar)
        #expect(words.body == "1 day in a row.")
    }

    @Test func noStreakAsksForOneAnswer() {
        let words = DailyReminder.copy(on: Self.at(15, 19), practiced: [Self.key(12)], next: "Your Story", calendar: Self.calendar)
        #expect(words.title == "Answer a question to start a streak")
        #expect(words.body == "Up next: Your Story.")
        let bare = DailyReminder.copy(on: Self.at(15, 19), practiced: [], next: nil, calendar: Self.calendar)
        #expect(bare.body.isEmpty)
    }

    @Test func aDayAfterTheLastPracticeStillCountsTheRun() {
        // Practiced the 13th and 14th: the 15th's reminder keeps the streak alive, the 16th's cannot.
        let practiced = Set([13, 14].map(Self.key))
        #expect(DailyReminder.copy(on: Self.at(15, 19), practiced: practiced, next: nil, calendar: Self.calendar).body == "2 days in a row.")
        #expect(DailyReminder.copy(on: Self.at(16, 19), practiced: practiced, next: nil, calendar: Self.calendar).title
            == "Answer a question to start a streak")
    }

    /// The run Home's flame shows: a week in a row earns a freeze, which carries the run over a
    /// missed day, so the next day's reminder still speaks of it.
    @Test func aFreezeKeepsTheRunTheReminderSpeaksOf() {
        let practiced = Set((7...13).map(Self.key))
        let streak = Activity.streakState(practiced, now: Self.at(15, 19).timeIntervalSince1970 * 1000, calendar: Self.calendar)
        #expect(streak.current == 7 && streak.frozen == [Self.key(14)])
        let words = DailyReminder.copy(on: Self.at(15, 19), practiced: practiced, next: nil, calendar: Self.calendar)
        #expect(words.title == "Practice today to keep your streak")
        #expect(words.body == "7 days in a row.")
    }

    @Test func laterRemindersSpendTheFreezesTheyWillNeed() {
        // A week up to yesterday holds one freeze: tomorrow's reminder spends it on today, the day
        // after has none left.
        let requests = DailyReminder.requests(
            practiced: Set((8...14).map(Self.key)), minutes: Self.evening, since: Self.at(1), next: nil, now: Self.at(15, 10),
            calendar: Self.calendar
        )
        #expect(requests.map(\.content.body) == ["7 days in a row.", "7 days in a row.", ""])
        #expect(requests.last?.content.title == "Answer a question to start a streak")
    }

    @Test func aTitleThatEndsInAQuestionMarkKeepsItsOwn() {
        let words = DailyReminder.copy(on: Self.at(15, 19), practiced: [], next: "Why investment banking?", calendar: Self.calendar)
        #expect(words.body == "Up next: Why investment banking?")
    }

    @Test func theCopyNeverSaysWSP() {
        let words = DailyReminder.copy(on: Self.at(15, 19), practiced: [Self.key(14)], next: "Your Story", calendar: Self.calendar)
        #expect(!(words.title + words.body).contains("WSP"))
    }

    // MARK: Requests

    @Test func eachFireDateIsOneRequestForThatDay() {
        let requests = DailyReminder.requests(
            practiced: [Self.key(14)], minutes: Self.evening, since: Self.at(1), next: "Your Story", now: Self.at(15, 10),
            calendar: Self.calendar
        )
        #expect(requests.map(\.identifier) == ["daily-reminder.2026-10-15", "daily-reminder.2026-10-16", "daily-reminder.2026-10-17"])
        let trigger = requests[0].trigger as? UNCalendarNotificationTrigger
        #expect(trigger?.repeats == false)
        #expect(trigger?.dateComponents.day == 15)
        #expect(trigger?.dateComponents.hour == 19)
        #expect(requests[0].content.body == "1 day in a row. Up next: Your Story.")
        // The next days can't know they'll be practiced: the streak is the one that ended yesterday.
        #expect(requests[1].content.title == "Answer a question to start a streak")
    }

    // MARK: Settings

    @Test @MainActor func settingsStartOffAtSevenAndAreKeptOnTheDevice() {
        let (defaults, suite) = makeSuite()
        defer { removeSuite(suite) }
        let first = ReminderSettings(defaults)
        #expect(!first.on)
        #expect(first.minutes == 19 * 60)
        #expect(!first.offerShown)
        #expect(first.since == nil)
        first.minutes = 8 * 60 + 15
        first.offerShown = true
        let second = ReminderSettings(defaults)
        #expect(second.minutes == 8 * 60 + 15)
        #expect(second.offerShown)
        #expect(!second.on)
        let time = Calendar.current.dateComponents([.hour, .minute], from: ReminderSettings.date(second.minutes))
        #expect(time.hour == 8 && time.minute == 15)
    }

    @Test @MainActor func turningItOffClearsTheDeniedNote() {
        let (defaults, suite) = makeSuite()
        defer { removeSuite(suite) }
        let settings = ReminderSettings(defaults)
        settings.turnOff()
        #expect(!settings.on && !settings.denied)
        #expect(!ReminderSettings(defaults).on)
    }

    // MARK: Moments

    private static func moment(
        days: [Int], seen: [Int]?, today: Int = 15, celebrated: Int? = nil, streak: Int,
        reminderOn: Bool = false, offerShown: Bool = false
    ) -> StreakMoment? {
        StreakMoment.moment(
            days: Set(days.map(key)), seen: seen.map { Set($0.map(key)) }, today: key(today), celebrated: celebrated.map(key),
            streak: streak, reminderOn: reminderOn, offerShown: offerShown
        )
    }

    @Test func aDayAlreadyPracticedAtLaunchSaysNothing() {
        #expect(Self.moment(days: [14, 15], seen: nil, streak: 2) == nil)
        #expect(Self.moment(days: [14, 15], seen: [14, 15], streak: 2) == nil)
    }

    @Test func theFirstPracticeOfTheDayIsAToast() {
        #expect(Self.moment(days: [14, 15], seen: [14], streak: 2) == .toast(2))
        // An empty launch looked at once is a baseline too.
        #expect(Self.moment(days: [15], seen: [], streak: 1, offerShown: true) == .toast(1))
    }

    @Test func itSpeaksOncePerDay() {
        #expect(Self.moment(days: [14, 15], seen: [14], celebrated: 15, streak: 2) == nil)
        #expect(Self.moment(days: [14, 15], seen: [14], celebrated: 14, streak: 2) == .toast(2))
    }

    @Test func milestonesGetASheetWithTheirLine() {
        for (n, line) in [(7, "A full week of practice."), (30, "A month of practice."), (100, "100 days of practice."), (365, "A year of practice.")] {
            #expect(Self.moment(days: [15], seen: [], streak: n) == .milestone(n))
            #expect(StreakMoment.line(n) == line)
        }
        #expect(Self.moment(days: [15], seen: [], streak: 8) == .toast(8))
    }

    @Test func theFirstDayOffersTheReminderOnceAndOnlyWithoutOne() {
        #expect(Self.moment(days: [15], seen: [], streak: 1) == .firstDay)
        #expect(Self.moment(days: [15], seen: [], streak: 1, reminderOn: true) == .toast(1))
        #expect(Self.moment(days: [15], seen: [], streak: 1, offerShown: true) == .toast(1))
    }
}
