import UIKit

enum ReceiptImage {
    /// Lado mayor de la foto guardada: se lee bien un ticket y ocupa unos cientos de KB.
    static let maxDimension: CGFloat = 2000

    /// Reduce la foto y la guarda en JPEG.
    static func compress(_ image: UIImage) -> Data? {
        let size = image.size
        let scale = min(1, maxDimension / max(size.width, size.height))
        let target = CGSize(width: size.width * scale, height: size.height * scale)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        let resized = UIGraphicsImageRenderer(size: target, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
        return resized.jpegData(compressionQuality: 0.7)
    }

    static func compress(data: Data) -> Data? {
        UIImage(data: data).flatMap(compress)
    }
}
