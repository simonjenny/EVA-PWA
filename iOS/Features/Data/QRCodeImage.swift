import CoreImage
import CoreImage.CIFilterBuiltins
import SwiftUI

/// QR-Code als SwiftUI-Bild (CoreImage, plattformneutral über CGImage).
enum QRCodeImage {
    static func make(_ string: String, scale: CGFloat = 8) -> Image? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(string.utf8)
        filter.correctionLevel = "M"
        guard let out = filter.outputImage?.transformed(by: .init(scaleX: scale, y: scale)),
              let cg = CIContext().createCGImage(out, from: out.extent) else { return nil }
        return Image(decorative: cg, scale: 1).interpolation(.none)
    }
}
