import SwiftUI
import PhotosUI

@main
struct VibeApp: App {
    var body: some Scene {
        WindowGroup {
            RootView().preferredColorScheme(.light)
        }
    }
}

struct RootView: View {
    @State private var intro = !CommandLine.arguments.contains("-demo") || CommandLine.arguments.contains("-intro")
    @State private var onboard = CommandLine.arguments.contains("-onboard")
        || (!CommandLine.arguments.contains("-demo") && !UserDefaults.standard.bool(forKey: "onboarded"))
    var body: some View {
        ZStack {
            HomeView()
            if onboard && !intro {
                OnboardingView {
                    UserDefaults.standard.set(true, forKey: "onboarded")
                    withAnimation(.easeOut(duration: 0.25)) { onboard = false }
                }
                .transition(.opacity)
                .zIndex(1)
            }
            if intro {
                IntroView { intro = false }
                    .transition(.opacity)
                    .zIndex(1)
            }
        }
    }
}

struct EditorSession: Identifiable {
    let id = UUID()
    let image: UIImage
    let presetID: String
    let stamp: Bool
    var model: EditorModel? = nil
}

struct SouvenirSession: Identifiable {
    let id = UUID()
    let image: UIImage
    var kind: SouvenirKind = .stamp
}

enum Route: Identifiable {
    case camera
    case pick(EditorSession)
    case editor(EditorSession)
    case souvenir(SouvenirSession)
    var id: String {
        switch self {
        case .souvenir(let s): return "souv" + s.id.uuidString
        case .camera: return "camera"
        case .pick(let s): return "pick" + s.id.uuidString
        case .editor(let s): return s.id.uuidString
        }
    }
}

struct HomeView: View {
    @ObservedObject private var loc = Loc.shared
    @State private var route: Route?
    @State private var settingsOpen = false
    @State private var plusOpen = false
    @State private var pickerItem: PhotosPickerItem?
    @State private var souvenirItem: PhotosPickerItem?

    var body: some View {
        ZStack {
            Color.paper.ignoresSafeArea()
            VStack(alignment: .leading, spacing: 22) {
                HStack {
                    Button { settingsOpen = true } label: {
                        Image(systemName: "slider.horizontal.3").font(.system(size: 16, weight: .semibold))
                            .frame(width: 38, height: 38).background(Color.white, in: Circle())
                            .foregroundStyle(Color.ink)
                    }
                    .buttonStyle(TactileStyle(scale: 0.9))
                    Spacer(); FlagToggle()
                }.padding(.top, 14)
                VStack(alignment: .leading, spacing: 6) {
                    Text("Vibe Camera")
                        .font(.system(size: 36, weight: .bold, design: .serif))
                        .foregroundStyle(Color.ink)
                    Text(tr("CHỤP · CHỈNH · PHIM"))
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .tracking(2).foregroundStyle(.secondary)
                }
                .padding(.top, 4)

                Button { route = .camera } label: {
                    bigCard(icon: "camera.fill", title: "Chụp ảnh", sub: "Xem trước bộ lọc phim trực tiếp", dark: true)
                }
                .buttonStyle(TactileStyle(scale: 0.97))
                PhotosPicker(selection: $pickerItem, matching: .images) {
                    bigCard(icon: "photo.on.rectangle", title: "Chọn từ thư viện", sub: "Chỉnh sửa ảnh có sẵn", dark: false)
                }
                .buttonStyle(TactileStyle(scale: 0.97))
                PhotosPicker(selection: $souvenirItem, matching: .images) {
                    bigCard(icon: "seal", title: L("Đồ lưu niệm", "Souvenirs"),
                            sub: L("Tem thư, vé, sticker, polaroid vẽ tay", "Hand-drawn stamps, tickets, stickers"), dark: false)
                }
                .buttonStyle(TactileStyle(scale: 0.97))
                Spacer()
                Text("\(L("Phiên bản", "Version")) \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")")
                    .font(.system(size: 11, design: .monospaced)).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
            }
            .padding(.horizontal, 20)
        }
        .sheet(isPresented: $settingsOpen) { SettingsView() }
        .sheet(isPresented: $plusOpen) { PlusView() }
        .fullScreenCover(item: $route) { r in
            switch r {
            case .camera:
                CameraView(onCapture: { img, preset, stamp in
                    let sess = EditorSession(image: img, presetID: preset, stamp: stamp)
                    route = AppSettings.shared.cameraPick ? .pick(sess) : .editor(sess)
                }, onClose: { route = nil })
            case .pick(let s):
                CameraPickView(image: s.image, presetID: s.presetID, stamp: s.stamp,
                               onRetake: { route = .camera },
                               onEdit: { m in route = .editor(EditorSession(image: s.image, presetID: s.presetID, stamp: s.stamp, model: m)) })
            case .souvenir(let s):
                SouvenirView(photo: s.image, kind: s.kind, onClose: { route = nil })
            case .editor(let s):
                if let m = s.model {
                    EditorView(model: m, onClose: { route = nil })
                } else {
                    EditorView(image: s.image, presetID: s.presetID, stamp: s.stamp, onClose: { route = nil })
                }
            }
        }
        .onAppear {
            // Chế độ kiểm thử giao diện (chỉ chạy khi có tham số -demo)
            let args = CommandLine.arguments
            if args.contains("-demo") && !args.contains("-intro") && !args.contains("-onboard") {
                let preset = args.first(where: { $0.hasPrefix("-preset=") })?.dropFirst(8) ?? "none"
                if args.contains("-en") { Loc.shared.lang = "en" }
                if args.contains("-vi") { Loc.shared.lang = "vi" }
                if args.contains("-settings") { settingsOpen = true; return }
                if args.contains("-plus") { plusOpen = true; return }
                if let a = args.first(where: { $0.hasPrefix("-souvenir=") }) {
                    var img = DemoSupport.sampleImage()
                    if let b = args.first(where: { $0.hasPrefix("-image=") }), let u = UIImage(contentsOfFile: String(b.dropFirst(7))) { img = u }
                    route = .souvenir(SouvenirSession(image: img, kind: SouvenirKind(rawValue: String(a.dropFirst(10))) ?? .stamp)); return
                }
                var demoImg = DemoSupport.sampleImage()
                if let a = args.first(where: { $0.hasPrefix("-image=") }),
                   let u = UIImage(contentsOfFile: String(a.dropFirst(7))) { demoImg = u }
                let sess = EditorSession(image: demoImg, presetID: String(preset), stamp: args.contains("-stamp"))
                route = args.contains("-cam") ? .camera : (args.contains("-pick") ? .pick(sess) : .editor(sess))
            }
        }
        .onChange(of: souvenirItem) { _, item in
            guard let item = item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self), let img = UIImage(data: data) {
                    try? await Task.sleep(nanoseconds: 450_000_000)
                    route = .souvenir(SouvenirSession(image: img.prepared(maxSide: 3000)))
                }
                souvenirItem = nil
            }
        }
        .onChange(of: pickerItem) { _, item in
            guard let item = item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self), let img = UIImage(data: data) {
                    // Chờ bảng chọn ảnh đóng hẳn rồi mới mở trình chỉnh (tránh lệch vùng an toàn)
                    try? await Task.sleep(nanoseconds: 450_000_000)
                    route = .editor(EditorSession(image: img.prepared(maxSide: 4096), presetID: "none", stamp: false))
                }
                pickerItem = nil
            }
        }
    }

    private func bigCard(icon: String, title: String, sub: String, dark: Bool) -> some View {
        HStack(spacing: 16) {
            ZStack {
                Circle().fill(dark ? Color.gold : Color.ink).frame(width: 54, height: 54)
                Image(systemName: icon).font(.system(size: 22, weight: .semibold)).foregroundStyle(dark ? Color.black : Color.goldLight)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(tr(title)).font(.system(size: 20, weight: .bold, design: .serif)).foregroundStyle(dark ? Color.white : Color.ink)
                Text(tr(sub)).font(.system(size: 13)).foregroundStyle(dark ? Color.white.opacity(0.7) : Color.secondary)
            }
            Spacer()
            Image(systemName: "chevron.right").foregroundStyle(dark ? Color.white.opacity(0.6) : Color.secondary)
        }
        .padding(18)
        .frame(maxWidth: .infinity)
        .background(dark ? Color.ink : Color.white, in: RoundedRectangle(cornerRadius: 22))
        .shadow(color: .black.opacity(0.08), radius: 14, y: 6)
    }
}
