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

/// A QR code on a white rounded card with a quiet zone around it.
struct QRCodeView: View {
    let text: String

    var body: some View {
        content
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white))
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
