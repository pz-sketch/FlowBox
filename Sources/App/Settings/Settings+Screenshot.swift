import AppKit
import AVFoundation
import SharedCore
import Carbon.HIToolbox
import os

extension SettingsWindowController {
    func buildScreenshotTab(tabView: NSTabView) {
        let stack = UIStyle.makeTab(tabView, identifier: "screenshot", label: L10n.tr("截图", "Screenshot"))

        stack.addArrangedSubview(sectionHeader(
            L10n.tr("框选截图", "Area Screenshot"),
            subtitle: L10n.tr("快捷键冻结屏幕 → 框选 → 标注 / 识别 → 复制或保存", "Hotkey to freeze → select → annotate / OCR → copy or save"),
            symbol: "camera.viewfinder",
            tint: UIStyle.Palette.Category.screenshot
        ))

        let screenCard = permissionStatusCard(
            name: L10n.tr("屏幕录制 / Screen Recording", "Screen Recording"),
            purpose: L10n.tr("用于冻结屏幕并读取截图内容。", "Required to freeze the screen and read screenshot content."),
            granted: PermissionManager.isScreenCaptureTrusted,
            settingsKey: "screenCapture"
        )
        stack.addArrangedSubview(screenCard)
        UIStyle.fillWidth(screenCard, in: stack)

        let inner = UIStyle.vStack(spacing: UIStyle.Metrics.sp10)

        // 快捷键录制
        let hotkeyRow = UIStyle.hStack(spacing: UIStyle.Metrics.sp10)
        let hotkeyLabelStack = UIStyle.vStack(spacing: UIStyle.Metrics.sp2)
        hotkeyLabelStack.addArrangedSubview(UIStyle.controlLabel(L10n.tr("截图快捷键", "Screenshot Hotkey")))
        shotHotKeyHint = UIStyle.label("", font: UIStyle.Text.caption(), color: UIStyle.Palette.danger)
        hotkeyLabelStack.addArrangedSubview(shotHotKeyHint)
        hotkeyRow.addArrangedSubview(hotkeyLabelStack)
        hotkeyRow.addArrangedSubview(UIStyle.spacer())

        shotRecorder = HotKeyRecorder()
        shotRecorder.setAccessibilityLabel(L10n.tr("截图快捷键录制器", "Screenshot hotkey recorder"))
        shotRecorder.placeholderString = L10n.tr("点击录制", "Click to record")
        shotRecorder.onChange = { [weak self] code, mods in
            self?.applyHotKey(code: code, mods: mods)
        }
        hotkeyRow.addArrangedSubview(shotRecorder)
        shotRecorder.widthAnchor.constraint(equalToConstant: 132).isActive = true
        inner.addArrangedSubview(hotkeyRow)
        UIStyle.fillWidth(hotkeyRow, in: inner)

        let sep1 = separatorView()
        inner.addArrangedSubview(sep1)
        UIStyle.fillWidth(sep1, in: inner)

        // 画笔颜色
        let colorRow = UIStyle.hStack(spacing: UIStyle.Metrics.sp10)
        let colorLabelStack = UIStyle.vStack(spacing: UIStyle.Metrics.sp2)
        colorLabelStack.addArrangedSubview(UIStyle.controlLabel(L10n.tr("画笔颜色", "Pen Color")))
        colorLabelStack.addArrangedSubview(UIStyle.label(
            L10n.tr("用于画笔、形状与文字标注；马赛克笔刷为画笔 5 倍宽", "Used for pen, shapes, and text; mosaic brush is 5× pen width"),
            font: UIStyle.Text.caption(),
            color: UIStyle.Palette.textSecondary
        ))
        colorRow.addArrangedSubview(colorLabelStack)
        colorRow.addArrangedSubview(UIStyle.spacer())

        penWell = NSColorWell(frame: NSRect(x: 0, y: 0, width: 42, height: 24))
        if #available(macOS 13.0, *) { penWell.colorWellStyle = .minimal }
        penWell.translatesAutoresizingMaskIntoConstraints = false
        penWell.widthAnchor.constraint(equalToConstant: 42).isActive = true
        penWell.heightAnchor.constraint(equalToConstant: 24).isActive = true
        penWell.setAccessibilityLabel(L10n.tr("画笔颜色", "Pen color"))
        penWell.setAccessibilityHelp(L10n.tr("选择截图标注画笔的颜色。", "Choose the color used by the screenshot annotation pen."))
        penWell.target = self
        penWell.action = #selector(penColorChanged)
        colorRow.addArrangedSubview(penWell)
        inner.addArrangedSubview(colorRow)
        UIStyle.fillWidth(colorRow, in: inner)

        let sep2 = separatorView()
        inner.addArrangedSubview(sep2)
        UIStyle.fillWidth(sep2, in: inner)

        // 笔宽
        let penRow = UIStyle.hStack(spacing: UIStyle.Metrics.sp10)
        penRow.addArrangedSubview(UIStyle.controlLabel(L10n.tr("画笔宽度", "Pen Width")))
        penRow.addArrangedSubview(UIStyle.spacer())
        penSlider = UIStyle.slider(value: config.screenshot.penWidth, min: 2, max: 14, target: self, action: #selector(penWidthChanged))
        penSlider.setAccessibilityLabel(L10n.tr("画笔宽度", "Pen width"))
        penSlider.setAccessibilityHelp(L10n.tr("调整截图标注画笔宽度。", "Adjust the screenshot annotation pen width."))
        penRow.addArrangedSubview(penSlider)
        penValueLabel = UIStyle.valueLabel()
        penRow.addArrangedSubview(penValueLabel)
        inner.addArrangedSubview(penRow)
        UIStyle.fillWidth(penRow, in: inner)

        let sep3 = separatorView()
        inner.addArrangedSubview(sep3)
        UIStyle.fillWidth(sep3, in: inner)

        // 马赛克粒度
        let mosaicRow = UIStyle.hStack(spacing: UIStyle.Metrics.sp10)
        mosaicRow.addArrangedSubview(UIStyle.controlLabel(L10n.tr("马赛克粒度", "Mosaic Size")))
        mosaicRow.addArrangedSubview(UIStyle.spacer())
        mosaicSlider = UIStyle.slider(value: config.screenshot.mosaicBlock, min: 6, max: 40, target: self, action: #selector(mosaicChanged))
        mosaicSlider.setAccessibilityLabel(L10n.tr("马赛克粒度", "Mosaic size"))
        mosaicSlider.setAccessibilityHelp(L10n.tr("调整马赛克方块大小。", "Adjust the mosaic block size."))
        mosaicRow.addArrangedSubview(mosaicSlider)
        mosaicValueLabel = UIStyle.valueLabel()
        mosaicRow.addArrangedSubview(mosaicValueLabel)
        inner.addArrangedSubview(mosaicRow)
        UIStyle.fillWidth(mosaicRow, in: inner)

        let shotCard = cardBox(containing: inner)
        stack.addArrangedSubview(shotCard)
        UIStyle.fillWidth(shotCard, in: stack)

        let tip = UIStyle.hint(
            L10n.tr("框选后松开鼠标出现工具条：画笔 / 形状 / 马赛克 / 文字 / 识别；Enter 或「确认」复制，⌘S 保存到桌面，Esc / 右键取消。", "Release to show toolbar: Pen / Shapes / Mosaic / Text / OCR. Enter or Done to copy, ⌘S to save to Desktop, Esc / Right-click to cancel.")
        )
        stack.addArrangedSubview(tip)
        UIStyle.fillWidth(tip, in: stack)
    }
}
