import Testing
import SharedCore
import CoreGraphics

@Suite("SelectionGeometry")
struct SelectionGeometryTests {

    private let bounds = CGRect(x: 0, y: 0, width: 1000, height: 800)
    private let rect = CGRect(x: 100, y: 100, width: 200, height: 150)

    @Test func deltaInRange() {
        let delta = SelectionGeometry.clampedDelta(rect: rect, bounds: bounds, dx: 50, dy: -30)
        #expect(delta == CGPoint(x: 50, y: -30))
        #expect(SelectionGeometry.offset(rect, by: delta) == CGRect(x: 150, y: 70, width: 200, height: 150))
    }

    @Test func deltaClampedAtEdges() {
        // 右/下极限: maxX 300 → 1000(可移 700), maxY 250 → 800(可移 550)
        #expect(SelectionGeometry.clampedDelta(rect: rect, bounds: bounds, dx: 9999, dy: 9999) == CGPoint(x: 700, y: 550))
        // 左/上极限: minX/minY 100 → 0(可移 -100)
        #expect(SelectionGeometry.clampedDelta(rect: rect, bounds: bounds, dx: -9999, dy: -9999) == CGPoint(x: -100, y: -100))
    }

    @Test func movedRectAlwaysInsideBounds() {
        let desires = [
            CGPoint(x: 9999, y: 9999), CGPoint(x: -9999, y: -9999),
            CGPoint(x: 500, y: -400), CGPoint(x: 12, y: 7),
        ]
        for d in desires {
            let delta = SelectionGeometry.clampedDelta(rect: rect, bounds: bounds, dx: d.x, dy: d.y)
            let moved = SelectionGeometry.offset(rect, by: delta)
            #expect(bounds.contains(moved))
            #expect(moved.size == rect.size)
        }
    }

    @Test func oversizedSelectionYieldsZeroDelta() {
        // 选区比屏幕还大时无法完全容纳,应保持不动而不是乱滑
        let huge = CGRect(x: -20, y: -20, width: 1200, height: 900)
        #expect(SelectionGeometry.clampedDelta(rect: huge, bounds: bounds, dx: 100, dy: 100) == .zero)
    }

    @Test func annotationPointsMoveWithSelection() {
        let points = [CGPoint(x: 120, y: 130), CGPoint(x: 260, y: 210)]
        let delta = CGPoint(x: 50, y: -30)
        let shifted = SelectionGeometry.offset(points, by: delta)
        #expect(shifted == [CGPoint(x: 170, y: 100), CGPoint(x: 310, y: 180)])
        // 与选区的相对位置保持不变(导出按选区原点裁切,错位就会画歪)
        let movedRect = SelectionGeometry.offset(rect, by: delta)
        for (before, after) in zip(points, shifted) {
            #expect(after.x - movedRect.minX == before.x - rect.minX)
            #expect(after.y - movedRect.minY == before.y - rect.minY)
        }
    }

    @Test func zeroDeltaKeepsPointsUntouched() {
        let points = [CGPoint(x: 120, y: 130)]
        #expect(SelectionGeometry.offset(points, by: .zero) == points)
    }

    @Test func pixelCropSnapsFractionalRetinaSelection() {
        // 1512x982 逻辑点 → 3024x1964 像素 (2x Retina)
        let screenBounds = CGRect(x: 0, y: 0, width: 1512, height: 982)
        let sel = CGRect(x: 100.25, y: 200.75, width: 50.3, height: 30.4)
        let crop = SelectionGeometry.pixelCrop(
            selection: sel,
            bounds: screenBounds,
            imageWidth: 3024,
            imageHeight: 1964
        )
        #expect(crop != nil)
        guard let crop else { return }
        // 像素坐标必须是整数边界,不带小数
        #expect(crop.pixelRect.minX == crop.pixelRect.minX.rounded())
        #expect(crop.pixelRect.minY == crop.pixelRect.minY.rounded())
        #expect(crop.pixelRect.width == crop.pixelRect.width.rounded())
        #expect(crop.pixelRect.height == crop.pixelRect.height.rounded())
        #expect(crop.pixelRect == CGRect(x: 201, y: 402, width: 100, height: 60))
        #expect(crop.alignedOrigin == CGPoint(x: 100.5, y: 201.0))
        #expect(crop.dpiWidth == 144.0)
        #expect(crop.dpiHeight == 144.0)
    }

    @Test func pixelCropClampsToImageBoundsAndMinimumSize() {
        let screenBounds = CGRect(x: 0, y: 0, width: 100, height: 100)
        let crop = SelectionGeometry.pixelCrop(
            selection: CGRect(x: -5, y: 99.9, width: 200, height: 5),
            bounds: screenBounds,
            imageWidth: 200,
            imageHeight: 200
        )
        #expect(crop != nil)
        #expect(crop?.pixelRect == CGRect(x: 0, y: 199, width: 200, height: 1))
        #expect(crop?.pixelWidth == 200)
        #expect(crop?.pixelHeight == 1)
    }

    @Test func pixelCropRejectsDegenerateInputs() {
        let validBounds = CGRect(x: 0, y: 0, width: 100, height: 100)
        #expect(SelectionGeometry.pixelCrop(selection: .zero, bounds: validBounds, imageWidth: 200, imageHeight: 200) == nil)
        #expect(SelectionGeometry.pixelCrop(selection: CGRect(x: 10, y: 10, width: 20, height: 20), bounds: .zero, imageWidth: 200, imageHeight: 200) == nil)
        #expect(SelectionGeometry.pixelCrop(selection: CGRect(x: 10, y: 10, width: 20, height: 20), bounds: validBounds, imageWidth: 0, imageHeight: 200) == nil)
    }

    @Test func pixelCropPreservesCrispSinglePixelLineWithoutBlur() {
        // 构造 200x200 白底并在 x=50 画一条 1px 纯黑竖线
        let cs = CGColorSpaceCreateDeviceRGB()
        let src = CGContext(
            data: nil, width: 200, height: 200,
            bitsPerComponent: 8, bytesPerRow: 0, space: cs,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        src.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
        src.fill(CGRect(x: 0, y: 0, width: 200, height: 200))
        src.setFillColor(red: 0, green: 0, blue: 0, alpha: 1)
        src.fill(CGRect(x: 50, y: 0, width: 1, height: 200))
        let bg = src.makeImage()!

        // 用典型的半像素偏移选区(20.25pt @ 2x = 40.5px)裁切
        let crop = SelectionGeometry.pixelCrop(
            selection: CGRect(x: 20.25, y: 20.25, width: 10, height: 10),
            bounds: CGRect(x: 0, y: 0, width: 100, height: 100),
            imageWidth: 200,
            imageHeight: 200
        )!
        let cropped = bg.cropping(to: crop.pixelRect)!
        let data = cropped.dataProvider!.data! as Data
        let bpr = cropped.bytesPerRow
        var darkPixels: [(Int, UInt8)] = []
        for x in 0..<cropped.width {
            let r = data[10 * bpr + x * 4]
            if r < 250 { darkPixels.append((x, r)) }
        }
        // 1px 黑线必须仍是单个纯黑像素(0),不能被插值糊成两个半灰像素(127/128)
        #expect(darkPixels.count == 1)
        #expect(darkPixels.first?.1 == 0)
    }
}
