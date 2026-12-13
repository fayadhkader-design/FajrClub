import AVFoundation
import SwiftUI
import UIKit

/// Native AVFoundation barcode scanner used both to register a bathroom item's barcode
/// (e.g. toothpaste or hand soap) and to scan it at Fajr to prove you left bed.
/// Strictly on-device — never records or uploads images or video.
public struct BarcodeScannerView: View {
    public let title: String
    public let subtitle: String
    public let expectedCode: String?
    public let onScanned: (String) -> Void

    @State private var cameraPermissionDenied = false
    @State private var mismatchMessage: String?
    @State private var lastScannedCode: String?

    public init(
        title: String,
        subtitle: String,
        expectedCode: String? = nil,
        onScanned: @escaping (String) -> Void
    ) {
        self.title = title
        self.subtitle = subtitle
        self.expectedCode = expectedCode
        self.onScanned = onScanned
    }

    private var hasCameraHardware: Bool {
        AVCaptureDevice.default(for: .video) != nil
    }

    public var body: some View {
        VStack(spacing: 14) {
            VStack(spacing: 6) {
                Text(title)
                    .font(FajrType.editorialTitle)
                    .foregroundStyle(FajrTheme.textPrimary)
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(FajrTheme.textSecondary)
                    .multilineTextAlignment(.center)
            }

            if hasCameraHardware && !cameraPermissionDenied {
                ZStack {
                    CameraBarcodeCaptureRepresentable { code in
                        handleScanned(code)
                    } onPermissionDenied: {
                        cameraPermissionDenied = true
                    }
                    .frame(height: 230)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(FajrTheme.accent, style: StrokeStyle(lineWidth: 1.5, dash: [8, 6]))
                        .frame(width: 210, height: 108)
                }
            } else {
                VStack(spacing: 12) {
                    Image(systemName: cameraPermissionDenied ? "camera" : "barcode.viewfinder")
                        .font(.title)
                        .foregroundStyle(FajrTheme.accent)
                    Text(cameraPermissionDenied
                         ? "Camera access is off in Settings. Enable Camera to scan barcodes."
                         : "Camera scanning is available on an iPhone.")
                        .font(.footnote)
                        .foregroundStyle(FajrTheme.textSecondary)
                        .multilineTextAlignment(.center)

                    if cameraPermissionDenied {
                        Button("Open Settings") {
                            if let url = URL(string: UIApplication.openSettingsURLString) {
                                UIApplication.shared.open(url)
                            }
                        }
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(FajrTheme.accent)
                    } else {
                        Button("Simulate Scan") {
                            handleScanned(expectedCode ?? "037000123456")
                        }
                        .buttonStyle(FajrSecondaryButtonStyle())
                    }
                }
                .padding(20)
                .frame(maxWidth: .infinity)
                .fajrGroup()
            }

            if let mismatchMessage {
                Text(mismatchMessage)
                    .font(.footnote)
                    .foregroundStyle(FajrTheme.destructive)
                    .multilineTextAlignment(.center)
            } else if let expectedCode, !expectedCode.isEmpty {
                Text("Registered item ending in ••••\(expectedCode.suffix(4))")
                    .font(.footnote)
                    .foregroundStyle(FajrTheme.sage)
            }
        }
    }

    private func handleScanned(_ rawCode: String) {
        let code = rawCode.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !code.isEmpty else { return }

        if let expectedCode, !expectedCode.isEmpty, code != expectedCode {
            if lastScannedCode != code {
                lastScannedCode = code
                mismatchMessage = "Scanned code (••••\(code.suffix(4))) didn't match your registered item. Scan your bathroom item!"
                HapticEngine.warning()
            }
            return
        }

        mismatchMessage = nil
        HapticEngine.success()
        onScanned(code)
    }
}

private struct CameraBarcodeCaptureRepresentable: UIViewControllerRepresentable {
    let onCodeDetected: (String) -> Void
    let onPermissionDenied: () -> Void

    func makeUIViewController(context: Context) -> BarcodeCameraViewController {
        let vc = BarcodeCameraViewController()
        vc.onCodeDetected = onCodeDetected
        vc.onPermissionDenied = onPermissionDenied
        return vc
    }

    func updateUIViewController(_ uiViewController: BarcodeCameraViewController, context: Context) {}
}

private final class BarcodeCameraViewController: UIViewController, AVCaptureMetadataOutputObjectsDelegate {
    var onCodeDetected: ((String) -> Void)?
    var onPermissionDenied: (() -> Void)?

    private let captureSession = AVCaptureSession()
    private var previewLayer: AVCaptureVideoPreviewLayer?
    private var didConfigure = false
    private var lastEmitTime: Date = .distantPast

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        requestAndStart()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        previewLayer?.frame = view.bounds
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        stopSession()
    }

    private func requestAndStart() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            configureAndRun()
        case .notDetermined:
            Task { @MainActor [weak self] in
                let granted = await AVCaptureDevice.requestAccess(for: .video)
                guard let self else { return }
                if granted {
                    self.configureAndRun()
                } else {
                    self.onPermissionDenied?()
                }
            }
        default:
            onPermissionDenied?()
        }
    }

    private func configureAndRun() {
        guard !didConfigure else {
            startSession()
            return
        }
        guard let device = AVCaptureDevice.default(for: .video),
              let input = try? AVCaptureDeviceInput(device: device),
              captureSession.canAddInput(input) else {
            return
        }

        captureSession.addInput(input)

        let output = AVCaptureMetadataOutput()
        guard captureSession.canAddOutput(output) else { return }
        captureSession.addOutput(output)
        output.setMetadataObjectsDelegate(self, queue: .main)
        let desired: [AVMetadataObject.ObjectType] = [.ean13, .ean8, .upce, .code128, .code39, .qr]
        output.metadataObjectTypes = desired.filter { output.availableMetadataObjectTypes.contains($0) }

        let layer = AVCaptureVideoPreviewLayer(session: captureSession)
        layer.videoGravity = .resizeAspectFill
        layer.frame = view.bounds
        view.layer.addSublayer(layer)
        previewLayer = layer
        didConfigure = true

        startSession()
    }

    private func startSession() {
        nonisolated(unsafe) let session = captureSession
        DispatchQueue.global(qos: .userInitiated).async {
            if !session.isRunning {
                session.startRunning()
            }
        }
    }

    private func stopSession() {
        nonisolated(unsafe) let session = captureSession
        DispatchQueue.global(qos: .userInitiated).async {
            if session.isRunning {
                session.stopRunning()
            }
        }
    }

    nonisolated func metadataOutput(
        _ output: AVCaptureMetadataOutput,
        didOutput metadataObjects: [AVMetadataObject],
        from connection: AVCaptureConnection
    ) {
        guard let readable = metadataObjects.first as? AVMetadataMachineReadableCodeObject,
              let code = readable.stringValue else {
            return
        }
        Task { @MainActor [weak self] in
            guard let self else { return }
            let now = Date()
            guard now.timeIntervalSince(self.lastEmitTime) > 0.9 else { return }
            self.lastEmitTime = now
            self.onCodeDetected?(code)
        }
    }
}
