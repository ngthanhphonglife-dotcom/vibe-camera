import SwiftUI

/// Hướng dẫn 3 trang, chỉ hiện ở lần mở app đầu tiên.
struct OnboardingView: View {
    @ObservedObject private var loc = Loc.shared
    let onDone: () -> Void
    @State private var page = 0

    private var pages: [(String, String, String)] {
        [
            ("camera.aperture", L("Chụp như máy ảnh phim", "Shoot like a film camera"),
             L("Màn trập cơ học, khẩu iris và rung xúc giác. Chỉnh tay phơi sáng, lấy nét, cân bằng trắng khi bạn muốn.",
               "A mechanical shutter, iris and haptics. Go manual with exposure, focus and white balance whenever you like.")),
            ("film.stack", L("Mỗi máy một màu phim", "Every camera has its own color"),
             L("Chọn máy ảnh trước hoặc sau khi chụp, xem ảnh được “tráng” ra màu của máy đó. Nhập LUT .cube của riêng bạn.",
               "Pick a camera before or after the shot and watch it develop. Import your own .cube LUTs.")),
            ("lock.shield", L("Riêng tư tuyệt đối", "Private by design"),
             L("Mọi thứ chạy ngay trên iPhone. Không tải ảnh lên, không quảng cáo, không theo dõi.",
               "Everything runs on your iPhone. No uploads, no ads, no tracking.")),
        ]
    }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.paper.ignoresSafeArea()
            VStack(spacing: 0) {
                TabView(selection: $page) {
                    ForEach(0..<3, id: \.self) { i in
                        VStack(spacing: 22) {
                            Spacer()
                            ZStack {
                                Circle().fill(Color.white).frame(width: 150, height: 150)
                                    .shadow(color: .black.opacity(0.08), radius: 18, y: 8)
                                Image(systemName: pages[i].0).font(.system(size: 64, weight: .light))
                                    .foregroundStyle(Color.gold)
                            }
                            Text(pages[i].1).font(.system(size: 26, weight: .bold)).foregroundStyle(Color.ink)
                                .multilineTextAlignment(.center)
                            Text(pages[i].2).font(.system(size: 16)).foregroundStyle(.secondary)
                                .multilineTextAlignment(.center).padding(.horizontal, 36)
                            Spacer()
                        }
                        .tag(i)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))

                HStack(spacing: 8) {
                    ForEach(0..<3, id: \.self) { i in
                        Capsule().fill(i == page ? Color.gold : Color.black.opacity(0.15))
                            .frame(width: i == page ? 22 : 8, height: 8)
                    }
                }
                .animation(.easeOut(duration: 0.2), value: page)
                .padding(.bottom, 22)

                Button {
                    Haptics.tap(.light)
                    if page < 2 { withAnimation { page += 1 } } else { onDone() }
                } label: {
                    Text(page < 2 ? L("Tiếp", "Next") : L("Bắt đầu", "Get started"))
                        .font(.system(size: 17, weight: .bold))
                        .frame(maxWidth: .infinity).frame(height: 54)
                        .background(Color.gold, in: RoundedRectangle(cornerRadius: 14))
                        .foregroundStyle(Color.black)
                }
                .buttonStyle(TactileStyle(scale: 0.97))
                .padding(.horizontal, 24).padding(.bottom, 34)
            }
            Button(L("Bỏ qua", "Skip")) { onDone() }
                .font(.system(size: 15, weight: .semibold)).foregroundStyle(Color.ink)
                .padding(.horizontal, 22).padding(.top, 10)
                .opacity(page < 2 ? 1 : 0)
        }
    }
}
