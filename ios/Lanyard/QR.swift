import CoreImage
import CoreImage.CIFilterBuiltins
import SwiftUI
import UIKit

/// Makes QR code images for WireGuard configs. The last result is cached
/// because the views re-render every second while stats come in.
enum QRCode {
    private static var cache: (text: String, image: UIImage?)?

    static func cached(_ text: String) -> UIImage? {
        if let cache = cache, cache.text == text { return cache.image }
        let image = make(text)
        cache = (text, image)
        return image
    }

    private static func make(_ text: String) -> UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage else { return nil }
        let context = CIContext()
        guard let cgImage = context.createCGImage(output, from: output.extent) else { return nil }
        return UIImage(cgImage: cgImage)
    }
}

/// A QR code on a white card with the standard's quiet zone and a soft shadow,
/// or a thin edge in dark mode.
struct QRCodeView: View {
    let text: String
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        content
            .padding(22)
            .background(.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay {
                if scheme == .dark {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(Theme.cardEdge, lineWidth: 1)
                }
            }
            .shadow(color: .black.opacity(scheme == .dark ? 0 : 0.08), radius: 15, y: 10)
    }

    @ViewBuilder private var content: some View {
        if let image = QRCode.cached(text) {
            Image(uiImage: image)
                .interpolation(.none)
                .resizable()
                .scaledToFit()
        } else {
            Image(systemName: "qrcode")
                .resizable()
                .scaledToFit()
                .foregroundStyle(Color.black.opacity(0.55))
        }
    }
}
