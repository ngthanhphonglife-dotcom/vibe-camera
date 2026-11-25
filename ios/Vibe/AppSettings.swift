import SwiftUI
import UIKit

/// Chuỗi song ngữ nhanh.
func L(_ vi: String, _ en: String) -> String { Loc.shared.lang == "en" ? en : vi }

/// Cài đặt của app (lưu trong máy).
final class AppSettings: ObservableObject {
    static let shared = AppSettings()
    private let d = UserDefaults.standard

    @Published var haptics: Bool { didSet { d.set(haptics, forKey: "s.haptics") } }
    @Published var mirrorFront: Bool { didSet { d.set(mirrorFront, forKey: "s.mirror") } }
    @Published var heif: Bool { didSet { d.set(heif, forKey: "s.heif") } }
    @Published var fullRes: Bool { didSet { d.set(fullRes, forKey: "s.fullres") } }
    @Published var defaultGrid: Bool { didSet { d.set(defaultGrid, forKey: "s.grid") } }
    @Published var defaultHist: Bool { didSet { d.set(defaultHist, forKey: "s.hist") } }
    @Published var cameraPick: Bool { didSet { d.set(cameraPick, forKey: "s.pick") } }
    @Published var hiddenPresets: Set<String> { didSet { d.set(Array(hiddenPresets), forKey: "s.hidden") } }

    init() {
        let ud = UserDefaults.standard
        func b(_ k: String, _ def: Bool) -> Bool { ud.object(forKey: k) == nil ? def : ud.bool(forKey: k) }
        haptics = b("s.haptics", true)
        mirrorFront = b("s.mirror", true)
        heif = b("s.heif", false)
        fullRes = b("s.fullres", true)
        defaultGrid = b("s.grid", false)
        defaultHist = b("s.hist", false)
        cameraPick = b("s.pick", true)
        hiddenPresets = Set(ud.stringArray(forKey: "s.hidden") ?? [])
    }

    var maxSide: CGFloat { fullRes ? 4096 : 2048 }
}

/// Thống kê chụp ảnh + thành tích.
final class AppStats: ObservableObject {
    static let shared = AppStats()
    private let d = UserDefaults.standard

    @Published private(set) var shutterCount: Int
    @Published private(set) var firstPhoto: Date?
    @Published private(set) var days: [String]
    @Published private(set) var styleCounts: [String: Int]

    private static let fmt: DateFormatter = {
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; f.locale = Locale(identifier: "en_US_POSIX"); return f
    }()

    init() {
        let ud = UserDefaults.standard
        shutterCount = ud.integer(forKey: "st.count")
        firstPhoto = ud.object(forKey: "st.first") as? Date
        days = ud.stringArray(forKey: "st.days") ?? []
        styleCounts = (ud.dictionary(forKey: "st.styles") as? [String: Int]) ?? [:]
    }

    func recordShot(preset: String) {
        shutterCount += 1
        if firstPhoto == nil { firstPhoto = Date() }
        let today = AppStats.fmt.string(from: Date())
        if !days.contains(today) { days.append(today); days.sort() }
        styleCounts[preset, default: 0] += 1
        d.set(shutterCount, forKey: "st.count")
        d.set(firstPhoto, forKey: "st.first")
        d.set(days, forKey: "st.days")
        d.set(styleCounts, forKey: "st.styles")
    }

    private var dates: [Date] { days.compactMap { AppStats.fmt.date(from: $0) }.sorted() }

    var maxStreak: Int {
        var best = 0, cur = 0
        var prev: Date?
        for x in dates {
            if let p = prev, Calendar.current.dateComponents([.day], from: p, to: x).day == 1 { cur += 1 } else { cur = 1 }
            best = max(best, cur); prev = x
        }
        return best
    }

    var currentStreak: Int {
        var n = 0
        var day = Calendar.current.startOfDay(for: Date())
        let set = Set(days)
        if !set.contains(AppStats.fmt.string(from: day)) {
            day = Calendar.current.date(byAdding: .day, value: -1, to: day) ?? day
        }
        while set.contains(AppStats.fmt.string(from: day)) {
            n += 1
            day = Calendar.current.date(byAdding: .day, value: -1, to: day) ?? day
        }
        return n
    }

    var favoriteStyle: (String, Int)? {
        styleCounts.max { $0.value < $1.value }.map { ($0.key, $0.value) }
    }
}
