import SwiftUI
import StoreKit

/// Gói Vibe PLUS qua Apple In-App Purchase (StoreKit 2).
final class PlusStore: ObservableObject {
    static let shared = PlusStore()
    static let monthly = "com.ngthanhphonglife.vibe.plus.monthly"
    static let yearly = "com.ngthanhphonglife.vibe.plus.yearly"
    static let lifetime = "com.ngthanhphonglife.vibe.plus.lifetime"
    /// Chỉ bán một gói trọn đời. Gói tháng/năm cũ vẫn được công nhận nếu ai đó đã mua.
    static let ids = [lifetime]
    static let entitlementIDs = [monthly, yearly, lifetime]

    /// Đọc nhanh ở mọi luồng (lưu đệm).
    static var isPlusCached: Bool { UserDefaults.standard.bool(forKey: "plus.active") }

    @Published private(set) var products: [Product] = []
    @Published private(set) var isPlus: Bool = PlusStore.isPlusCached
    @Published private(set) var loaded = false
    @Published var busy = false
    @Published var message: String?

    private var updates: Task<Void, Never>?

    init() {
        updates = Task.detached { [weak self] in
            for await r in Transaction.updates {
                if case .verified(let t) = r { await t.finish() }
                await self?.refresh()
            }
        }
        Task { await load(); await refresh() }
    }

    func load() async {
        let list = (try? await Product.products(for: PlusStore.ids)) ?? []
        let order = PlusStore.ids
        let sorted = list.sorted { (order.firstIndex(of: $0.id) ?? 9) < (order.firstIndex(of: $1.id) ?? 9) }
        await MainActor.run {
            self.products = sorted
            self.loaded = true
        }
    }

    func refresh() async {
        var active = false
        for await r in Transaction.currentEntitlements {
            if case .verified(let t) = r, t.revocationDate == nil, PlusStore.entitlementIDs.contains(t.productID) {
                if let exp = t.expirationDate, exp < Date() { continue }
                active = true
            }
        }
        UserDefaults.standard.set(active, forKey: "plus.active")
        await MainActor.run {
            self.isPlus = active
            LUTStore.shared.objectWillChange.send()
        }
    }

    func buy(_ p: Product) async {
        await MainActor.run { busy = true; message = nil }
        defer { Task { @MainActor in self.busy = false } }
        do {
            let r = try await p.purchase()
            switch r {
            case .success(let v):
                if case .verified(let t) = v {
                    await t.finish()
                    await refresh()
                    await MainActor.run { message = L("Cảm ơn bạn đã ủng hộ Vibe!", "Thanks for supporting Vibe!") }
                } else {
                    await MainActor.run { message = L("Không xác minh được giao dịch.", "Couldn't verify the purchase.") }
                }
            case .pending:
                await MainActor.run { message = L("Giao dịch đang chờ duyệt.", "Purchase is pending approval.") }
            case .userCancelled: break
            @unknown default: break
            }
        } catch {
            await MainActor.run { message = L("Chưa mua được: ", "Purchase failed: ") + error.localizedDescription }
        }
    }

    func restore() async {
        await MainActor.run { busy = true; message = nil }
        try? await AppStore.sync()
        await refresh()
        await MainActor.run {
            busy = false
            message = isPlus ? L("Đã khôi phục PLUS.", "PLUS restored.") : L("Không tìm thấy giao dịch nào.", "No purchases found.")
        }
    }
}

/// Màn mua Vibe PLUS.
struct PlusView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var store = PlusStore.shared
    @ObservedObject private var loc = Loc.shared
    @State private var selected = PlusStore.lifetime
    @State private var manage = false
    @State private var showPrivacy = false

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.paper.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 18) {
                    VStack(spacing: 8) {
                        CameraBody(open: 0.5)
                            .scaleEffect(0.45).frame(width: 110, height: 110)
                            .shadow(color: .black.opacity(0.12), radius: 10, y: 5)
                        HStack(spacing: 8) {
                            Text("Vibe").font(.system(size: 34, weight: .heavy, design: .serif))
                            Text("PLUS").font(.system(size: 18, weight: .heavy, design: .rounded))
                                .padding(.horizontal, 10).padding(.vertical, 3)
                                .overlay(Capsule().stroke(Color.ink, lineWidth: 2.5))
                        }
                        Text(store.isPlus ? L("Bạn đang là thành viên PLUS ✦", "You're a PLUS member ✦")
                                          : L("Mở khóa toàn bộ máy ảnh phim & ủng hộ Vibe", "Unlock every film camera & support Vibe"))
                            .font(.system(size: 15)).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    }
                    .padding(.top, 30)

                    VStack(alignment: .leading, spacing: 12) {
                        benefit("camera.filters", L("Thêm 14 bộ lọc phim: 800, Slide, Điện ảnh, Noir, Dùng 1 lần…", "14 more film styles: 800, Slide, Cinema, Noir, Disposable…"))
                        benefit("camera.on.rectangle", L("Mở khóa mọi máy ảnh khi chọn máy sau khi chụp", "Every camera unlocked in the camera picker"))
                        benefit("sparkles", L("Bộ lọc mới trong các bản cập nhật sau", "New styles in future updates"))
                        benefit("heart.fill", L("Ủng hộ nhà phát triển độc lập tại Việt Nam", "Support an independent developer in Vietnam"))
                    }
                    .padding(18)
                    .background(Color.white, in: RoundedRectangle(cornerRadius: 20))

                    if store.isPlus {
                        Button { manage = true } label: {
                            Text(L("Cảm ơn bạn đã ủng hộ Vibe ♥", "Thank you for supporting Vibe ♥"))
                                .font(.system(size: 16, weight: .bold)).frame(maxWidth: .infinity).frame(height: 52)
                                .background(Color.gold, in: RoundedRectangle(cornerRadius: 14)).foregroundStyle(Color.black)
                        }
                    } else if store.products.isEmpty {
                        VStack(spacing: 8) {
                            if !store.loaded { ProgressView() }
                            Text(store.loaded ? L("Chưa tải được các gói từ App Store. Gói mới tạo cần vài giờ để Apple kích hoạt, hãy thử lại sau.", "Couldn't load plans from the App Store yet. New plans can take a few hours to activate — try again later.")
                                              : L("Đang tải các gói…", "Loading plans…"))
                                .font(.system(size: 13)).foregroundStyle(.secondary).multilineTextAlignment(.center)
                            if store.loaded {
                                Button(L("Thử lại", "Try again")) { Task { await store.load() } }.font(.system(size: 14, weight: .semibold))
                            }
                        }
                        .padding(.vertical, 10)
                    } else {
                        VStack(spacing: 10) {
                            ForEach(store.products, id: \.id) { p in planCard(p) }
                        }
                        Button {
                            if let p = store.products.first(where: { $0.id == selected }) ?? store.products.first {
                                Task { await store.buy(p) }
                            }
                        } label: {
                            ZStack {
                                Text(L("Tiếp tục", "Continue")).font(.system(size: 17, weight: .bold))
                                if store.busy { ProgressView().tint(.black).frame(maxWidth: .infinity, alignment: .trailing).padding(.trailing, 18) }
                            }
                            .frame(maxWidth: .infinity).frame(height: 54)
                            .background(Color.gold, in: RoundedRectangle(cornerRadius: 14))
                            .foregroundStyle(Color.black)
                        }
                        .buttonStyle(TactileStyle(scale: 0.97))
                        .disabled(store.busy)
                    }

                    if let m = store.message {
                        Text(m).font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.gold).multilineTextAlignment(.center)
                    }

                    HStack(spacing: 18) {
                        Button(L("Khôi phục", "Restore")) { Task { await store.restore() } }
                        Button(L("Điều khoản", "Terms")) {
                            if let u = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/") { UIApplication.shared.open(u) }
                        }
                        Button(L("Quyền riêng tư", "Privacy")) { showPrivacy = true }
                    }
                    .font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.ink)

                    Text(L("Trả một lần, dùng mãi mãi, không tự gia hạn. Tiền được trừ vào tài khoản Apple khi xác nhận mua. Dùng chung được trên các thiết bị cùng Apple ID bằng nút Khôi phục.",
                           "One-time payment, yours forever, no renewals. Payment is charged to your Apple ID at confirmation. Use Restore to unlock on your other devices with the same Apple ID."))
                        .font(.system(size: 11)).foregroundStyle(.secondary).multilineTextAlignment(.center)
                        .padding(.bottom, 30)
                }
                .padding(.horizontal, 20)
            }
            Button { dismiss() } label: {
                Image(systemName: "xmark").font(.system(size: 14, weight: .bold))
                    .frame(width: 34, height: 34).background(Color.white, in: Circle()).foregroundStyle(Color.ink)
            }
            .padding(16)
        }
        .preferredColorScheme(.light)
        .manageSubscriptionsSheet(isPresented: $manage)
        .sheet(isPresented: $showPrivacy) { NavigationStack { PrivacyView() } }
    }

    private func benefit(_ icon: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon).font(.system(size: 16, weight: .semibold)).foregroundStyle(Color.gold).frame(width: 24)
            Text(text).font(.system(size: 15)).foregroundStyle(Color.ink)
        }
    }

    private func planCard(_ p: Product) -> some View {
        let on = p.id == selected
        let title: String = {
            switch p.id {
            case PlusStore.monthly: return L("Hằng tháng", "Monthly")
            case PlusStore.yearly: return L("Hằng năm", "Yearly")
            default: return L("Trọn đời", "Lifetime")
            }
        }()
        let unit: String = {
            switch p.id {
            case PlusStore.monthly: return L("/tháng", "/month")
            case PlusStore.yearly: return L("/năm", "/year")
            default: return L(" một lần", " once")
            }
        }()
        return Button { selected = p.id; Haptics.tap(.light) } label: {
            HStack {
                Image(systemName: on ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 22)).foregroundStyle(on ? Color.gold : Color(white: 0.75))
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(title).font(.system(size: 17, weight: .bold))
                        if p.id == PlusStore.yearly {
                            Text(L("TIẾT KIỆM NHẤT", "BEST VALUE")).font(.system(size: 9, weight: .heavy, design: .monospaced))
                                .padding(.horizontal, 6).padding(.vertical, 2)
                                .background(Color.gold, in: Capsule()).foregroundStyle(Color.black)
                        }
                    }
                    if p.id == PlusStore.yearly, let m = store.products.first(where: { $0.id == PlusStore.monthly }) {
                        let save = 1 - (NSDecimalNumber(decimal: p.price).doubleValue / max(1, NSDecimalNumber(decimal: m.price).doubleValue * 12))
                        if save > 0.05 {
                            Text(L("Rẻ hơn \(Int(save * 100))% so với trả theo tháng", "\(Int(save * 100))% less than monthly"))
                                .font(.system(size: 12)).foregroundStyle(.secondary)
                        }
                    }
                }
                Spacer()
                Text(p.displayPrice + unit).font(.system(size: 15, weight: .semibold, design: .monospaced))
            }
            .padding(16)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(on ? Color.gold : Color.black.opacity(0.06), lineWidth: on ? 2.5 : 1))
            .foregroundStyle(Color.ink)
        }
        .buttonStyle(TactileStyle(scale: 0.98))
    }
}
