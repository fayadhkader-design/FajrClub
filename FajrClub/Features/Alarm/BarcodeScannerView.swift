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
            VStack(spacing: 4) {
                Text(title)
                    .font(.headline)
                    .foregroundStyle(FajrTheme.textPrimary)
                Text(subtitle)
                    .font(.caption)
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
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))

                    // Reticle overlay
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(FajrTheme.horizonGold, style: StrokeStyle(lineWidth: 2, dash: [8, 6]))
                        .frame(width: 210, height: 110)
                }
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(FajrTheme.borderStrong, lineWidth: 1)
                )
            } else {
                VStack(spacing: 10) {
                    Image(systemName: cameraPermissionDenied ? "camera.fill.badge.ellipsis" : "barcode.viewfinder")
                        .font(.system(size: 36))
                        .foregroundStyle(FajrTheme.horizonGold)
                    Text(cameraPermissionDenied
                         ? "Camera access is off in iOS Settings. Enable Camera for FajrClub to scan barcodes."
                         : "Live camera scanner is active on physical iPhone hardware.")
                        .font(.caption)
                        .foregroundStyle(FajrTheme.textSecondary)
                        .multilineTextAlignment(.center)

                    if cameraPermissionDenied {
                        Button("Open iOS Settings") {
                            if let url = URL(string: UIApplication.openSettingsURLString) {
                                UIApplication.shared.open(url)
                            }
                        }
                        .font(.caption.weight(.bold))
                        .foregroundStyle(FajrTheme.horizonGold)
                    } else {
                        Button("Simulate Scan (Simulator)") {
                            handleScanned(expectedCode ?? "037000123456")
                        }
                        .buttonStyle(FajrSecondaryButtonStyle())
                    }
                }
                .padding(20)
                .frame(maxWidth: .infinity)
                .fajrCard()
            }

            if let mismatchMessage {
                Text(mismatchMessage)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(FajrTheme.coralWarning)
                    .multilineTextAlignment(.center)
            } else if let expectedCode, !expectedCode.isEmpty {
                Text("Registered barcode ending in ••••\(expectedCode.suffix(4))")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(FajrTheme.emerald)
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
        view.backgroundColor = UIColor(red: 0.035, green: 0.047, blue: 0.071, alpha: 1.0)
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
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                DispatchQueue.main.async {
                    if granted {
                        self?.configureAndRun()
                    } else {
                        self?.onPermissionDenied?()
                    }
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
