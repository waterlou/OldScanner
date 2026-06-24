import AppKit

struct ScannedPage: Identifiable {
    let id = UUID()
    let image: NSImage
    let pageNumber: Int
    let isBackSide: Bool

    init(image: NSImage, pageNumber: Int, isBackSide: Bool = false) {
        self.image = image
        self.pageNumber = pageNumber
        self.isBackSide = isBackSide
    }

    var displayLabel: String {
        if isBackSide {
            return "Page \(pageNumber) (Back)"
        }
        return "Page \(pageNumber)"
    }

    static func isBlank(_ image: NSImage) -> Bool {
        guard let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return false }

        let ciImage = CIImage(cgImage: cgImage)
        let extent = CIVector(cgRect: ciImage.extent)
        guard let filter = CIFilter(name: "CIAreaAverage", parameters: [kCIInputImageKey: ciImage, kCIInputExtentKey: extent]),
              let output = filter.outputImage
        else { return false }

        let context = CIContext(options: [.workingColorSpace: NSNull()])
        var bitmap = [UInt8](repeating: 0, count: 4)
        context.render(output,
                       toBitmap: &bitmap,
                       rowBytes: 4,
                       bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
                       format: .RGBA8,
                       colorSpace: nil)

        let sum = Int(bitmap[0]) + Int(bitmap[1]) + Int(bitmap[2])
        let avg = Double(sum) / (3.0 * 255.0)
        return avg >= 0.94
    }
}
