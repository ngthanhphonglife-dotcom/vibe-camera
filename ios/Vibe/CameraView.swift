import SwiftUI

struct GridLines: View {
    var body: some View {
        GeometryReader { g in
            Path { p in
                for i in 1..<3 {
                    let x = g.size.width * CGFloat(i) / 3
                    let y = g.size.height * CGFloat(i) / 3
                    p.move(to: CGPoint(x: x, y: 0)); p.addLine(to: CGPoint(x: x, y: g.size.height))
                    p.move(to: CGPoint(x: 0, y: y)); p.addLine(to: CGPoint(x: g.size.width, y: y))
                }
            }
            .stroke(Color.white.opacity(0.5), lineWidth: 1)
        }
        .allowsHitTesting(false)
    }
}

struct CameraView: View {
    @ObservedObject private var loc = Loc.shared
    @StateObject private var cam = CameraService()
    let onCapture: (UIImage, String, Bool) -> Void
    let onClose: () -> Void

    @State private var presetID = "none"
    @State private var grid = false
    @State private var timer = 0
    @State private var stamp = false
    @State private var countdown = 0
    @State private var shooting = false
    @State private var iris: CGFloat = 0

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 0) {
                topBar
                preview
                filterRow
                shutter
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            cam.start()
            Haptics.tap(.light)
            withAnimation(.easeOut(duration: 0.6).delay(0.25)) { iris = 1 }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { Haptics.tap(.rigid) }
        }
        .onDisappear { cam.stop() }
        .onChange(of: presetID) { _, v in cam.livePreset = v }
    }

    private var topBar: some View {
        HStack(spacing: 10) {
            roundButton("xmark") { onClose() }
            Spacer()
            roundButton(cam.flashOn ? "bolt.fill" : "bolt.slash", active: cam.flashOn) { cam.flashOn.toggle() }
            roundButton("grid", active: grid) { grid.toggle() }
            Button {
                timer = timer == 0 ? 3 : (timer == 3 ? 10 : 0)
            } label: {
                Text(timer == 0 ? "Hẹn giờ" : "\(timer)s")
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .padding(.horizontal, 12).frame(height: 38)
                    .background(timer > 0 ? Color.gold : Color.white.opacity(0.15), in: Capsule())
                    .foregroundStyle(timer > 0 ? Color.black : Color.white)
            }
            Button {
                stamp.toggle()
            } label: {
                Text(tr("Tem ngày"))
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .padding(.horizontal, 12).frame(height: 38)
                    .background(stamp ? Color.gold : Color.white.opacity(0.15), in: Capsule())
                    .foregroundStyle(stamp ? Color.black : Color.white)
            }
            roundButton("arrow.triangle.2.circlepath.camera") { cam.flip() }
        }
        .padding(.horizontal, 12)
        .padding(.top, 14).padding(.bottom, 8)
    }

    private func roundButton(_ icon: String, active: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .semibold))
                .frame(width: 38, height: 38)
                .background(active ? Color.gold : Color.white.opacity(0.15), in: Circle())
                .foregroundStyle(active ? Color.black : Color.white)
        }
    }

    private var preview: some View {
        ZStack {
            if !cam.authorized {
                Text(tr("Hãy cho phép Camera trong Cài đặt → Vibe"))
                    .foregroundStyle(.white).multilineTextAlignment(.center).padding()
            } else if let f = cam.frame {
                Image(uiImage: f).resizable().scaledToFit()
            } else {
                ProgressView().tint(.white)
            }
            if grid { GridLines() }
            IrisOverlay(open: iris)
            if countdown > 0 {
                Text("\(countdown)")
                    .font(.system(size: 120, weight: .bold, design: .serif))
                    .foregroundStyle(.white).shadow(radius: 20)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
    }

    private var filterRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Presets.all) { p in
                    Button { presetID = p.id } label: {
                        Text(tr(p.name).uppercased())
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            .padding(.horizontal, 12).frame(height: 32)
                            .background(presetID == p.id ? Color.gold : Color.white.opacity(0.15), in: RoundedRectangle(cornerRadius: 9))
                            .foregroundStyle(presetID == p.id ? Color.black : Color.white)
                    }
                }
            }
            .padding(.horizontal, 12)
        }
        .frame(height: 44)
    }

    private var shutter: some View {
        Button { shoot() } label: {
            ZStack {
                Circle().stroke(Color.white, lineWidth: 4).frame(width: 78, height: 78)
                Circle().stroke(Color.gold, lineWidth: 2).frame(width: 68, height: 68)
                Circle().fill(Color.white).frame(width: 58, height: 58)
            }
        }
        .buttonStyle(TactileStyle(scale: 0.9))
        .disabled(shooting)
        .padding(.top, 14).padding(.bottom, 28)
    }

    private func shoot() {
        shooting = true
        Task {
            if timer > 0 {
                for i in stride(from: timer, to: 0, by: -1) {
                    countdown = i
                    try? await Task.sleep(nanoseconds: 1_000_000_000)
                }
                countdown = 0
            }
            // Lá khẩu đóng-mở như màn trập
            Haptics.tap(.heavy)
            withAnimation(.easeIn(duration: 0.08)) { iris = 0 }
            try? await Task.sleep(nanoseconds: 110_000_000)
            withAnimation(.easeOut(duration: 0.25)) { iris = 1 }
            cam.capture { img in
                shooting = false
                onCapture(img, presetID, stamp)
            }
        }
    }
}
