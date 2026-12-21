import SwiftUI
import UIKit
import CoreImage.CIFilterBuiltins

/// What a QR code is being shown for.
struct CarolShare: Identifiable {
    let title: String
    let subtitle: String
    let url: URL
    var id: URL { url }
}

/// A QR code for all carols, a church or one song. Anyone who scans it can read the carols in a
/// browser, with or without the app. The same code keeps working as songs are added.
struct CarolShareSheet: View {
    let share: CarolShare
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let qr = CarolQRCode.image(for: share.url.absoluteString)
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    Text(share.title).font(.title2.weight(.semibold)).multilineTextAlignment(.center)
                    Text(share.subtitle).font(.subheadline).foregroundStyle(.secondary)
                    if let qr {
                        Image(uiImage: qr)
                            .interpolation(.none)
                            .resizable()
                            .scaledToFit()
                            .frame(maxWidth: 280)
                            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                            .accessibilityLabel("QR code for \(share.title)")
                        Text("Scan with any phone camera. No app needed.")
                            .font(.subheadline).multilineTextAlignment(.center)
                    } else {
                        Text("Couldn't create the QR code. You can still share the link.")
                            .font(.subheadline).multilineTextAlignment(.center)
                    }
                    ShareLink(item: share.url, message: Text(share.title)) {
                        Text("Share link").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    if let qr {
                        let picture = Image(uiImage: qr)
                        ShareLink(item: picture, preview: SharePreview(share.title, image: picture)) {
                            Text("Share QR image").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.large)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 16)
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } }
            }
        }
        .presentationDetents([.large])
    }
}

enum CarolQRCode {
    private static let pointsPerModule: CGFloat = 24
    private static let quietZoneModules: CGFloat = 3

    /// `text` drawn as a black-on-white QR code; black on white scans best, whatever the app theme.
    static func image(for text: String) -> UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage else { return nil }
        let scaled = output.transformed(by: CGAffineTransform(scaleX: pointsPerModule, y: pointsPerModule))
        guard let code = CIContext().createCGImage(scaled, from: scaled.extent) else { return nil }
        let margin = quietZoneModules * pointsPerModule
        let side = scaled.extent.width + margin * 2
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(x: 0, y: 0, width: side, height: side))
            context.cgContext.interpolationQuality = .none
            UIImage(cgImage: code).draw(in: CGRect(x: margin, y: margin, width: scaled.extent.width, height: scaled.extent.height))
        }
    }
}
