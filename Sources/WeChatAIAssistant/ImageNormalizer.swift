import CoreGraphics

enum ImageNormalizer {
    // Chat pane = full image minus the left conversation-list sidebar.
    static func chatPaneRect(imageWidth: Int, imageHeight: Int, sidebarRatio: CGFloat) -> CGRect {
        let x = (CGFloat(imageWidth) * sidebarRatio).rounded()
        return CGRect(x: x, y: 0, width: CGFloat(imageWidth) - x, height: CGFloat(imageHeight))
    }

    // Crop to chat pane then downscale so the long edge == targetLongEdge.
    static func normalize(_ image: CGImage, targetLongEdge: Int, sidebarRatio: CGFloat = 0.28) -> CGImage? {
        let crop = chatPaneRect(imageWidth: image.width, imageHeight: image.height, sidebarRatio: sidebarRatio)
        guard let cropped = image.cropping(to: crop) else { return nil }

        let longEdge = max(cropped.width, cropped.height)
        guard longEdge > targetLongEdge else { return cropped }
        let scale = CGFloat(targetLongEdge) / CGFloat(longEdge)
        let newW = Int(CGFloat(cropped.width) * scale)
        let newH = Int(CGFloat(cropped.height) * scale)

        guard let ctx = CGContext(
            data: nil, width: newW, height: newH,
            bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        ctx.interpolationQuality = .high
        ctx.draw(cropped, in: CGRect(x: 0, y: 0, width: newW, height: newH))
        return ctx.makeImage()
    }
}
