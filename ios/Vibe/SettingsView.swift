import SwiftUI
import StoreKit

/// Màn Cài đặt (mở từ nút điều chỉnh trên thân máy hoặc màn hình chính).
struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.requestReview) private var requestReview
    @ObservedObject private var loc = Loc.shared
    @ObservedObject private var st = AppSettings.shared
    @ObservedObject private var stats = AppStats.shared
    @ObservedObject private var luts = LUTStore.shared
    @State private var page: Page?
    @State private var showPlus = false
    @ObservedObject private var plus = PlusStore.shared

    enum Page: String, Identifiable { case styles, capture, controls, guide, privacy, achievements; var id: String { rawValue } }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Button { showPlus = true } label: { plusCard }.buttonStyle(TactileStyle(scale: 0.98))
                    bigRow(icon: "camera.filters", tint: .gold, title: L("Bộ lọc", "Styles"), sub: L("Ẩn/hiện bộ lọc và LUT của bạn", "Show or hide styles and your LUTs")) { page = .styles }
                    bigRow(icon: "photo.badge.checkmark", tint: .ink, title: L("Chụp", "Capture"), sub: L("Định dạng, độ phân giải, camera trước", "Format, resolution, front camera")) { page = .capture }
                    bigRow(icon: "switch.2", tint: .gold, title: L("Điều khiển", "Controls"), sub: L("Rung, lưới, biểu đồ, chọn máy ảnh", "Haptics, grid, histogram, camera picker")) { page = .controls }
                    bigRow(icon: "book.closed", tint: .ink, title: L("Hướng dẫn", "Guide"), sub: L("Cách dùng Vibe Camera", "How to use Vibe Camera")) { page = .guide }

                    section(L("THÀNH TÍCH", "ACHIEVEMENTS"))
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 12) {
                            ForEach(achievements, id: \.title) { a in AchievementCard(a: a) }
                        }
                        .padding(.horizontal, 2).padding(.vertical, 4)
                    }

                    section(L("THỐNG KÊ", "STATS"))
                    card {
                        statRow("photo", L("Ảnh đầu tiên", "First photo"), stats.firstPhoto.map { $0.formatted(date: .long, time: .omitted) } ?? "—")
                        divider
                        statRow("camera.aperture", L("Số lần bấm máy", "Shutter count"), "\(stats.shutterCount)")
                        divider
                        statRow("calendar", L("Số ngày đã chụp", "Days used"), "\(stats.days.count)")
                        divider
                        statRow("bolt", L("Chuỗi hiện tại", "Current streak"), "\(stats.currentStreak)")
                        divider
                        statRow("trophy", L("Chuỗi dài nhất", "Max streak"), "\(stats.maxStreak)")
                        divider
                        statRow("cube", L("Bộ lọc dùng nhiều nhất", "Most used style"),
                                stats.favoriteStyle.map { "\(styleName($0.0)) (\($0.1))" } ?? "—")
                    }

                    section(L("NGÔN NGỮ", "LANGUAGE"))
                    card {
                        HStack {
                            Image(systemName: "globe").frame(width: 28).foregroundStyle(Color.gold)
                            Text(L("Ngôn ngữ", "Language"))
                            Spacer()
                            FlagToggle()
                        }
                        .padding(.vertical, 6)
                    }

                    section(L("HỖ TRỢ", "SUPPORT"))
                    card {
                        linkRow("star", L("Đánh giá app", "Rate the app")) { requestReview() }
                        divider
                        linkRow("hand.raised", L("Quyền riêng tư", "Privacy")) { page = .privacy }
                    }

                    VStack(spacing: 6) {
                        Text("Vibe Camera").font(.system(size: 20, weight: .bold, design: .serif))
                        Text(L("Chụp · Chỉnh · Phim", "Shoot · Edit · Film"))
                            .font(.system(size: 11, weight: .semibold, design: .monospaced)).tracking(2).foregroundStyle(.secondary)
                        Text("\(L("Phiên bản", "Version")) \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "") (\(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? ""))")
                            .font(.system(size: 12, design: .monospaced)).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 24)
                }
                .padding(.horizontal, 16).padding(.top, 8)
            }
            .background(Color.paper.ignoresSafeArea())
            .navigationTitle("Vibe Camera")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark").font(.system(size: 14, weight: .bold))
                            .frame(width: 32, height: 32).background(Color.white, in: Circle())
                            .foregroundStyle(Color.ink)
                    }
                }
            }
            .navigationDestination(item: $page) { p in
                switch p {
                case .styles: StylesSettings()
                case .capture: CaptureSettings()
                case .controls: ControlsSettings()
                case .guide: GuideView()
                case .privacy: PrivacyView()
                case .achievements: EmptyView()
                }
            }
        }
        .tint(Color.gold)
        .preferredColorScheme(.light)
        .sheet(isPresented: $showPlus) { PlusView() }
    }

    // MARK: Thành phần

    private var plusCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text("Vibe").font(.system(size: 28, weight: .heavy, design: .serif))
                        Text("PLUS").font(.system(size: 16, weight: .heavy, design: .rounded))
                            .padding(.horizontal, 10).padding(.vertical, 3)
                            .overlay(Capsule().stroke(Color.ink, lineWidth: 2.5))
                    }
                    Text(L("Mở khóa thêm tính năng & ủng hộ Vibe", "Unlock more features & support Vibe"))
                        .font(.system(size: 14))
                }
                Spacer()
                Image(systemName: "sparkles").font(.system(size: 30, weight: .semibold)).foregroundStyle(Color.gold)
            }
            .padding(18)
            .background(LinearGradient(colors: [Color.goldLight.opacity(0.9), Color.white], startPoint: .topLeading, endPoint: .bottomTrailing))
            HStack {
                Text(plus.isPlus ? L("Bạn đang là thành viên PLUS", "You're a PLUS member") : L("Mua một lần 19.000đ, dùng trọn đời", "One-time purchase, yours for life")).font(.system(size: 14))
                Spacer()
                Text(plus.isPlus ? L("QUẢN LÝ", "MANAGE") : L("XEM GÓI", "SEE PLANS")).font(.system(size: 10, weight: .bold, design: .monospaced)).foregroundStyle(Color.gold)
                Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(Color.gold)
            }
            .padding(.horizontal, 18).padding(.vertical, 12)
            .background(Color.white)
        }
        .foregroundStyle(Color.ink)
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .shadow(color: .black.opacity(0.06), radius: 10, y: 4)
    }

    private func bigRow(icon: String, tint: Color, title: String, sub: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 16) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14).fill(tint == .gold ? AnyShapeStyle(LinearGradient(colors: [.goldLight, .gold], startPoint: .top, endPoint: .bottom)) : AnyShapeStyle(Color.ink))
                    Image(systemName: icon).font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(tint == .gold ? Color.black : Color.goldLight)
                }
                .frame(width: 52, height: 52)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.system(size: 19, weight: .bold, design: .serif))
                    Text(sub).font(.system(size: 13)).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(.secondary)
            }
            .padding(16)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 20))
            .shadow(color: .black.opacity(0.05), radius: 8, y: 3)
            .foregroundStyle(Color.ink)
        }
        .buttonStyle(TactileStyle(scale: 0.98))
    }

    private func section(_ t: String) -> some View {
        Text(t).font(.system(size: 12, weight: .semibold, design: .monospaced)).tracking(2)
            .foregroundStyle(.secondary).padding(.top, 10).padding(.leading, 4)
    }

    private func card<C: View>(@ViewBuilder _ c: () -> C) -> some View {
        VStack(spacing: 0) { c() }
            .padding(.horizontal, 16).padding(.vertical, 6)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 20))
            .shadow(color: .black.opacity(0.05), radius: 8, y: 3)
    }

    private var divider: some View { Divider().padding(.leading, 40) }

    private func statRow(_ icon: String, _ title: String, _ value: String) -> some View {
        HStack {
            Image(systemName: icon).frame(width: 28).foregroundStyle(Color.gold)
            Text(title)
            Spacer()
            Text(value).font(.system(size: 15, weight: .semibold, design: .monospaced)).foregroundStyle(.secondary)
        }
        .padding(.vertical, 12)
    }

    private func linkRow(_ icon: String, _ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Image(systemName: icon).frame(width: 28).foregroundStyle(Color.gold)
                Text(title).foregroundStyle(Color.ink)
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: 13)).foregroundStyle(.secondary)
            }
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
    }

    private func styleName(_ id: String) -> String {
        if id.hasPrefix("lut:") { return String(id.dropFirst(4)) }
        return tr(Presets.find(id).name)
    }

    private var achievements: [Achievement] {
        [
            Achievement(icon: "camera", title: L("Tấm đầu tiên", "First shot"), sub: L("Chụp tấm ảnh đầu tiên", "Take your first photo"), progress: min(1, Double(stats.shutterCount))),
            Achievement(icon: "bolt.fill", title: L("5 ngày liền", "5-day streak"), sub: L("Chụp 5 ngày liên tiếp", "Shoot 5 days in a row"), progress: min(1, Double(stats.maxStreak) / 5)),
            Achievement(icon: "camera.aperture", title: L("Thợ chụp", "Shutterbug"), sub: L("Chụp 50 tấm", "Take 50 photos"), progress: min(1, Double(stats.shutterCount) / 50)),
            Achievement(icon: "film", title: L("Cuộn phim", "Full roll"), sub: L("Chụp 36 tấm trong 7 ngày khác nhau", "Shoot on 7 different days"), progress: min(1, Double(stats.days.count) / 7)),
            Achievement(icon: "cube.transparent", title: L("Nhà pha màu", "Colorist"), sub: L("Nhập 1 LUT của riêng bạn", "Import your own LUT"), progress: luts.names.isEmpty ? 0 : 1),
            Achievement(icon: "star.fill", title: L("Trăm tấm", "Centurion"), sub: L("Chụp 100 tấm", "Take 100 photos"), progress: min(1, Double(stats.shutterCount) / 100)),
        ]
    }
}

struct Achievement {
    let icon: String, title: String, sub: String, progress: Double
}

struct AchievementCard: View {
    let a: Achievement
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ZStack {
                Circle().stroke(Color(white: 0.9), lineWidth: 8)
                Circle().trim(from: 0, to: a.progress)
                    .stroke(Color.gold, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                if a.progress >= 1 {
                    Image(systemName: a.icon).font(.system(size: 26, weight: .bold)).foregroundStyle(Color.gold)
                } else {
                    Text("\(Int(a.progress * 100))%").font(.system(size: 18, weight: .heavy, design: .rounded))
                }
            }
            .frame(width: 78, height: 78)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
            Text(a.title).font(.system(size: 16, weight: .bold))
            Text(a.sub).font(.system(size: 12)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(14)
        .frame(width: 160, height: 200)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 20))
        .shadow(color: .black.opacity(0.05), radius: 8, y: 3)
        .foregroundStyle(Color.ink)
    }
}

// MARK: - Trang con

private struct SettingsPage<C: View>: View {
    let title: String
    @ViewBuilder var content: C
    var body: some View {
        Form { content }
            .scrollContentBackground(.hidden)
            .background(Color.paper.ignoresSafeArea())
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
    }
}

struct StylesSettings: View {
    @ObservedObject private var st = AppSettings.shared
    @ObservedObject private var luts = LUTStore.shared
    var body: some View {
        SettingsPage(title: L("Bộ lọc", "Styles")) {
            Section(footer: Text(L("Bộ lọc tắt sẽ không hiện ở camera và màn chỉnh ảnh.", "Hidden styles won't appear in the camera or editor."))) {
                ForEach(Presets.all.filter { $0.id != "none" }) { p in
                    toggle(p.id, tr(p.name))
                }
            }
            if !luts.names.isEmpty {
                Section(L("LUT của bạn", "Your LUTs")) {
                    ForEach(luts.names, id: \.self) { n in
                        toggle("lut:" + n, n)
                            .swipeActions { Button(role: .destructive) { luts.delete(n) } label: { Label(L("Xóa", "Delete"), systemImage: "trash") } }
                    }
                }
            }
        }
    }
    private func toggle(_ id: String, _ name: String) -> some View {
        Toggle(name, isOn: Binding(get: { !st.hiddenPresets.contains(id) },
                                   set: { v in if v { st.hiddenPresets.remove(id) } else { st.hiddenPresets.insert(id) } }))
    }
}

struct CaptureSettings: View {
    @ObservedObject private var st = AppSettings.shared
    var body: some View {
        SettingsPage(title: L("Chụp", "Capture")) {
            Section(footer: Text(L("HEIF nhẹ hơn khoảng một nửa so với JPEG mà vẫn giữ chất lượng.", "HEIF is about half the size of JPEG at the same quality."))) {
                Picker(L("Định dạng lưu", "Save format"), selection: $st.heif) {
                    Text("JPEG").tag(false)
                    Text("HEIF").tag(true)
                }
            }
            Section {
                Picker(L("Độ phân giải", "Resolution"), selection: $st.fullRes) {
                    Text(L("Cao (4096 px)", "High (4096 px)")).tag(true)
                    Text(L("Tiết kiệm (2048 px)", "Compact (2048 px)")).tag(false)
                }
                Toggle(L("Lật ảnh camera trước như gương", "Mirror front camera"), isOn: $st.mirrorFront)
            }
        }
    }
}

struct ControlsSettings: View {
    @ObservedObject private var st = AppSettings.shared
    var body: some View {
        SettingsPage(title: L("Điều khiển", "Controls")) {
            Section {
                Toggle(L("Rung phản hồi", "Haptics"), isOn: $st.haptics)
                Toggle(L("Hiện lưới khi chụp", "Show grid"), isOn: $st.defaultGrid)
                Toggle(L("Hiện biểu đồ sáng", "Show histogram"), isOn: $st.defaultHist)
            }
            Section(footer: Text(L("Tắt để chụp xong vào thẳng màn chỉnh ảnh.", "Turn off to go straight to the editor after shooting."))) {
                Toggle(L("Chọn máy ảnh sau khi chụp", "Choose camera after shooting"), isOn: $st.cameraPick)
            }
        }
    }
}

struct GuideView: View {
    private var items: [(String, String, String)] {
        [
            ("slider.horizontal.3", L("Cài đặt", "Settings"), L("Mở cài đặt chụp, điều khiển, bộ lọc và thống kê.", "Open capture, controls, styles and stats.")),
            ("bolt.fill", L("Công tắc flash", "Flash switch"), L("Gạt để bật/tắt đèn flash.", "Slide to turn the flash on or off.")),
            ("a.circle", L("Đồng xu A/M", "A/M coin"), L("Lật giữa tự động và chỉnh tay (ISO, tốc độ màn trập).", "Flip between auto and manual (ISO, shutter speed).")),
            ("viewfinder", L("Khung ngắm", "Viewfinder"), L("Chạm để lấy nét và đo sáng tại điểm đó.", "Tap to focus and meter on that spot.")),
            ("camera.filters", L("Dải bộ lọc", "Style ribbon"), L("Kéo ngang để đổi bộ lọc phim, xem trước trực tiếp.", "Drag sideways to change the film style, live.")),
            ("plusminus", L("Bánh xe phơi sáng", "Exposure wheel"), L("Kéo lên/xuống: chỉnh EV (chế độ A) hoặc tốc độ màn trập (chế độ M).", "Drag up/down: EV in A mode, shutter speed in M mode.")),
            ("1.circle", L("Trống ống kính", "Lens drum"), L("Kéo để đổi 0.5× / 1× / 2× / tele.", "Drag to switch 0.5× / 1× / 2× / tele.")),
            ("circle.fill", L("Nút chụp", "Shutter"), L("Bấm để chụp. Có thể hẹn giờ 3 hoặc 10 giây.", "Press to shoot. Timer 3 or 10 seconds available.")),
            ("thermometer.medium", "WB", L("Cân bằng trắng 2600K – 9000K.", "White balance 2600K – 9000K.")),
            ("scope", L("Lấy nét tay", "Manual focus"), L("Xoay vòng từ gần đến xa. Bật Viền nét để thấy chỗ đang nét.", "Turn from near to far. Enable Peaking to see what's sharp.")),
            ("chart.bar", L("Biểu đồ sáng", "Histogram"), L("Bên trái là vùng tối, bên phải là vùng sáng. Tránh dồn sát hai mép.", "Shadows left, highlights right. Avoid piling up at either edge.")),
            ("line.diagonal", L("Sọc vằn", "Zebra"), L("Sọc đỏ: cháy sáng. Sọc xanh: quá tối.", "Red stripes: blown highlights. Blue: crushed shadows.")),
            ("cube.transparent", "LUT", L("Ở tab Lọc khi chỉnh ảnh, bấm + để nhập file .cube.", "In the editor's Filters tab, tap + to import a .cube file.")),
        ]
    }
    var body: some View {
        List {
            ForEach(items, id: \.1) { it in
                HStack(alignment: .top, spacing: 14) {
                    Image(systemName: it.0).font(.system(size: 18, weight: .semibold)).foregroundStyle(Color.gold).frame(width: 28)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(it.1).font(.system(size: 16, weight: .bold))
                        Text(it.2).font(.system(size: 14)).foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 4)
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color.paper.ignoresSafeArea())
        .navigationTitle(L("Hướng dẫn", "Guide"))
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct PrivacyView: View {
    var body: some View {
        ScrollView {
            Text(L("""
Vibe Camera xử lý ảnh hoàn toàn trên iPhone của bạn.

• Không tải ảnh lên máy chủ nào.
• Không thu thập dữ liệu cá nhân, không quảng cáo, không theo dõi.
• Camera chỉ dùng khi bạn mở màn hình chụp.
• Thư viện ảnh chỉ dùng để chọn ảnh cần chỉnh và lưu ảnh bạn đã chỉnh.
• Thống kê (số lần chụp, chuỗi ngày) chỉ lưu trong máy.
""", """
Vibe Camera processes photos entirely on your iPhone.

• No photos are uploaded to any server.
• No personal data collection, no ads, no tracking.
• The camera is only used while the capture screen is open.
• Photo library access is only used to pick photos to edit and save your edits.
• Stats (shutter count, streaks) stay on your device.
"""))
            .font(.system(size: 15))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
        }
        .background(Color.paper.ignoresSafeArea())
        .navigationTitle(L("Quyền riêng tư", "Privacy"))
        .navigationBarTitleDisplayMode(.inline)
    }
}
