import AVFoundation
import SwiftUI

/// Scans the code the web page shows, or takes it typed, and connects to that page.
struct ScanPage: View {
    let remote: Remote
    let onJoined: () -> Void
    @State private var camera: Bool?
    @State private var typing = false
    @State private var typed = ""
    @State private var joining = false
    @State private var problem: String?
    @Environment(\.scenePhase) private var phase

    var body: some View {
        ZStack {
            if camera == true {
                Scanner(running: phase == .active) { text in
                    if let code = Remote.code(in: text), problem == nil { join(code) }
                }
                .ignoresSafeArea().accessibilityHidden(true)
            }
            RoundedRectangle(cornerRadius: 24).strokeBorder(Color.brand, lineWidth: 3).frame(width: 250, height: 250).allowsHitTesting(false)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(alignment: .bottom) {
            VStack(spacing: 14) {
                Text(verbatim: words).font(.subheadline).multilineTextAlignment(.center)
                Button { typing = true } label: { Pill(text: "Type the code") }.buttonStyle(.plain).disabled(joining)
            }
            .padding(.horizontal, 24).padding(.vertical, 18).frame(maxWidth: .infinity).background(Color.back.opacity(0.75))
        }
        .page("Remote")
        .alert("Code on the web page", isPresented: $typing) {
            TextField("123456", text: $typed).keyboardType(.numberPad)
            Button("Connect") {
                if let code = Remote.code(in: typed) { join(code) } else { problem = "The code has six digits." }
                typed = ""
            }
            Button("Cancel", role: .cancel) { typed = "" }
        }
        .task { camera = AVCaptureDevice.default(for: .video) == nil ? false : await AVCaptureDevice.requestAccess(for: .video) }
        // the same code is still in front of the camera: give the message time to be read
        .task(id: problem) {
            if problem == nil { return }
            try? await Task.sleep(for: .seconds(4))
            if !Task.isCancelled { problem = nil }
        }
    }

    private var words: String {
        if joining { return "Connecting..." }
        if let problem { return problem }
        if camera == false { return "To scan the code, allow the camera for fanime in the phone's Settings. You can also type the code." }
        return "Open fanime in the browser, press the same icon there, and point the camera at the code."
    }

    private func join(_ code: String) {
        if joining { return }
        joining = true
        Task {
            problem = await remote.join(code)
            joining = false
            if problem == nil { onJoined() }
        }
    }
}

/// The camera's picture; says every QR code it sees.
private struct Scanner: UIViewRepresentable {
    let running: Bool
    let onCode: (String) -> Void

    final class Screen: UIView, AVCaptureMetadataOutputObjectsDelegate {
        override static var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var video: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
        var onCode: (String) -> Void = { _ in }
        private let session = AVCaptureSession()
        private let line = DispatchQueue(label: "scan") // starting the camera takes a while

        func prepare() {
            guard let camera = AVCaptureDevice.default(for: .video), let input = try? AVCaptureDeviceInput(device: camera), session.canAddInput(input) else { return }
            session.addInput(input)
            let output = AVCaptureMetadataOutput()
            guard session.canAddOutput(output) else { return }
            session.addOutput(output)
            output.setMetadataObjectsDelegate(self, queue: .main)
            output.metadataObjectTypes = [.qr]
            video.session = session
            video.videoGravity = .resizeAspectFill
        }

        func run(_ on: Bool) {
            nonisolated(unsafe) let session = session
            line.async { if on, !session.isRunning { session.startRunning() } else if !on, session.isRunning { session.stopRunning() } }
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            // the picture turns with the phone
            let angle: CGFloat = switch window?.windowScene?.interfaceOrientation {
            case .landscapeRight: 0
            case .landscapeLeft: 180
            case .portraitUpsideDown: 270
            default: 90
            }
            if let connection = video.connection, connection.isVideoRotationAngleSupported(angle) { connection.videoRotationAngle = angle }
        }

        nonisolated func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput objects: [AVMetadataObject], from connection: AVCaptureConnection) {
            guard let text = objects.compactMap({ ($0 as? AVMetadataMachineReadableCodeObject)?.stringValue }).first else { return }
            MainActor.assumeIsolated { onCode(text) } // the queue above is the main one
        }
    }

    func makeUIView(context: Context) -> Screen {
        let screen = Screen()
        screen.prepare()
        return screen
    }

    func updateUIView(_ screen: Screen, context: Context) {
        screen.onCode = onCode
        screen.run(running)
    }

    static func dismantleUIView(_ screen: Screen, coordinator: ()) { screen.run(false) }
}
