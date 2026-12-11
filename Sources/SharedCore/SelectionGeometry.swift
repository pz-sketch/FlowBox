import CoreGraphics
import Foundation

/// 截图选区拖动的纯计算部分:把「鼠标位移」换算成「选区实际位移」并夹在屏幕内。
///
/// 标注笔画与选区共用同一套绝对坐标(导出时按选区原点平移裁切),
/// 因此两者必须用同一个 delta 平移,相对位置才不会错开。
/// 这里不依赖 AppKit,便于单测覆盖。
public enum SelectionGeometry {

    /// 把期望位移夹到边界内,使 `rect` 平移后完整落在 `bounds` 里。
    ///
    /// - 正常情况:`rect` 小于 `bounds`,返回落在 [minDelta, maxDelta] 内的位移。
    /// - 退化情况:`rect` 比 `bounds` 还大(理论上不该出现),无法完全容纳,
    ///   此时返回零位移而不是乱滑,避免选区被推出屏幕。
    public static func clampedDelta(rect: CGRect, bounds: CGRect, dx: CGFloat, dy: CGFloat) -> CGPoint {
        let minDX = bounds.minX - rect.minX
        let maxDX = bounds.maxX - rect.maxX
        let minDY = bounds.minY - rect.minY
        let maxDY = bounds.maxY - rect.maxY
        let x = minDX <= maxDX ? min(max(dx, minDX), maxDX) : 0
        let y = minDY <= maxDY ? min(max(dy, minDY), maxDY) : 0
        return CGPoint(x: x, y: y)
    }

    /// 按位移整体平移矩形
    public static func offset(_ rect: CGRect, by delta: CGPoint) -> CGRect {
        rect.offsetBy(dx: delta.x, dy: delta.y)
    }

    /// 按同一位移平移一组点(标注顶点),保持与选区的相对位置
    public static func offset(_ points: [CGPoint], by delta: CGPoint) -> [CGPoint] {
        guard delta.x != 0 || delta.y != 0 else { return points }
        return points.map { CGPoint(x: $0.x + delta.x, y: $0.y + delta.y) }
    }

    /// 像素空间裁切描述:把视图点坐标选区对齐到原图整像素边界,避免导出时亚像素重采样发糊。
    public struct PixelCrop: Equatable, Sendable {
        /// 原图(顶左原点)里的整像素裁切区域
        public let pixelRect: CGRect
        /// 对齐回视图点坐标后的原点(供标注笔画与裁切背景严格对齐)
        public let alignedOrigin: CGPoint
        /// X/Y 方向点 → 像素比例
        public let scaleX: CGFloat
        public let scaleY: CGFloat

        public var pixelWidth: Int { Int(pixelRect.width) }
        public var pixelHeight: Int { Int(pixelRect.height) }
        /// PNG 元数据 DPI(72 × scale,Retina 2x 即 144 DPI)
        public var dpiWidth: Double { Double(scaleX * 72) }
        public var dpiHeight: Double { Double(scaleY * 72) }
    }

    /// 把视图坐标选区映射为原图整像素裁切区(夹在图像范围内,至少 1×1 像素)。
    ///
    /// 鼠标/触控板事件的点坐标常带小数(如 100.37pt),乘以 Retina 缩放比后仍落在
    /// 亚像素位置。若直接按浮点偏移重绘整张截图并开启高质量插值,每个像素都会被
    /// 重采样导致文字发糊;对齐到整像素边界并用 `CGImage.cropping(to:)` 直裁可实现
    /// 1:1 无损像素输出。
    public static func pixelCrop(
        selection: CGRect,
        bounds: CGRect,
        imageWidth: Int,
        imageHeight: Int
    ) -> PixelCrop? {
        guard bounds.width > 0, bounds.height > 0,
              imageWidth > 0, imageHeight > 0,
              selection.width > 0, selection.height > 0 else {
            return nil
        }
        let scaleX = CGFloat(imageWidth) / bounds.width
        let scaleY = CGFloat(imageHeight) / bounds.height

        let minX = max(0, min(imageWidth - 1, Int((selection.minX * scaleX).rounded())))
        let minY = max(0, min(imageHeight - 1, Int((selection.minY * scaleY).rounded())))
        let maxX = max(minX + 1, min(imageWidth, Int((selection.maxX * scaleX).rounded())))
        let maxY = max(minY + 1, min(imageHeight, Int((selection.maxY * scaleY).rounded())))

        let pixelRect = CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
        let alignedOrigin = CGPoint(x: CGFloat(minX) / scaleX, y: CGFloat(minY) / scaleY)
        return PixelCrop(
            pixelRect: pixelRect,
            alignedOrigin: alignedOrigin,
            scaleX: scaleX,
            scaleY: scaleY
        )
    }
}
