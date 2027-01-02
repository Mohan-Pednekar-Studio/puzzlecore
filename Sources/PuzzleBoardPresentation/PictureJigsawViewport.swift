import Foundation
import PuzzleMechanics

/// One affine mapping from integer scene units to the offered view rectangle.
/// The same viewport maps outlines, image transforms and board cell targets.
public struct PictureJigsawViewport: Equatable, Sendable {
    public let scale: CGFloat
    public let origin: CGPoint

    /// A placed scene fits the entire assembled picture, not each piece's bounds.
    public static func board(_ scene: PictureJigsawPresentation, in size: CGSize) -> Self? {
        fit(minX: 0, minY: 0, maxX: scene.pictureWidth, maxY: scene.pictureHeight, in: size)
    }

    /// A tray tile fits its engine-supplied pose bounds, including tab overflow.
    public static func tile(_ drawing: PictureJigsawDrawing, in size: CGSize) -> Self? {
        let b = drawing.bounds
        return fit(minX: b.minX, minY: b.minY, maxX: b.maxX, maxY: b.maxY, in: size)
    }

    private static func fit(minX: Int, minY: Int, maxX: Int, maxY: Int, in size: CGSize) -> Self? {
        let width = CGFloat(maxX) - CGFloat(minX)
        let height = CGFloat(maxY) - CGFloat(minY)
        guard width > 0, height > 0, size.width > 0, size.height > 0,
              size.width.isFinite, size.height.isFinite else { return nil }
        let scale = min(size.width / width, size.height / height)
        guard scale > 0, scale.isFinite else { return nil }
        return .init(scale: scale, origin: .init(x: (size.width - width * scale) / 2 - CGFloat(minX) * scale,
                                                  y: (size.height - height * scale) / 2 - CGFloat(minY) * scale))
    }

    public func point(_ point: PictureJigsawPoint) -> CGPoint {
        .init(x: origin.x + scale * CGFloat(point.x), y: origin.y + scale * CGFloat(point.y))
    }

    public func outline(_ drawing: PictureJigsawDrawing) -> [CGPoint] {
        drawing.clipOutline.map(point)
    }

    public func cellRect(_ cell: Int, in scene: PictureJigsawPresentation) -> CGRect? {
        guard scene.columns > 0, scene.rows > 0, scene.unitsPerCell > 0,
              scene.cells.indices.contains(cell), cell / scene.columns < scene.rows else { return nil }
        let side = CGFloat(scene.unitsPerCell) * scale
        return .init(x: origin.x + CGFloat(cell % scene.columns) * side,
                     y: origin.y + CGFloat(cell / scene.columns) * side,
                     width: side, height: side)
    }

    /// Compose the authoritative source-picture-to-scene affine transform
    /// with the viewport. Clip in view coordinates, then draw the *whole*
    /// source image under this transform. Never recrop a piece independently.
    public func imageTransform(_ transform: PictureJigsawImageTransform) -> PictureJigsawViewportTransform {
        .init(a: CGFloat(transform.a) * scale, b: CGFloat(transform.b) * scale,
              c: CGFloat(transform.c) * scale, d: CGFloat(transform.d) * scale,
              tx: origin.x + CGFloat(transform.tx) * scale, ty: origin.y + CGFloat(transform.ty) * scale)
    }
}

public struct PictureJigsawViewportTransform: Equatable, Sendable {
    public let a: CGFloat
    public let b: CGFloat
    public let c: CGFloat
    public let d: CGFloat
    public let tx: CGFloat
    public let ty: CGFloat

    public func point(_ point: PictureJigsawPoint) -> CGPoint {
        let x = CGFloat(point.x), y = CGFloat(point.y)
        return .init(x: a*x+c*y+tx, y: b*x+d*y+ty)
    }
}
