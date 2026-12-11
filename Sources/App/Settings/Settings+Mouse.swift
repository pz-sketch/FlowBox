import AppKit
import AVFoundation
import SharedCore
import Carbon.HIToolbox
import os

extension SettingsWindowController {
    func buildMouseTab(tabView: NSTabView) {
        let stack = UIStyle.makeTab(tabView, identifier: "mouse", label: L10n.tr("鼠标", "Mouse"))

        stack.addArrangedSubview(sectionHeader(
            L10n.tr("鼠标", "Mouse"),
            subtitle: L10n.tr("滚轮方向与平滑滚动(类似 Mos)", "Wheel direction & smooth scrolling (like Mos)"),
            symbol: "computermouse.fill",
            tint: UIStyle.Palette.Category.mouse
        ))
        let accessibilityCard = permissionStatusCard(
            name: L10n.tr("辅助功能 / Accessibility", "Accessibility"),
            purpose: L10n.tr("用于拦截外接鼠标滚轮事件，触控板不受影响。", "Required to intercept external mouse wheel events; trackpad is unaffected."),
            granted: PermissionManager.isEffectivelyTrusted,
            settingsKey: "accessibility"
        )
        stack.addArrangedSubview(accessibilityCard)
        UIStyle.fillWidth(accessibilityCard, in: stack)

        let inner = UIStyle.vStack(spacing: UIStyle.Metrics.sp12)

        // 反转滚轮
        reverseCheck = UIStyle.switchRow(
            L10n.tr("反转外接鼠标滚轮方向", "Reverse external mouse wheel"),
            subtitle: L10n.tr("仅作用于外接鼠标滚轮，触控板自然滚动不受影响", "Applies only to external mice; trackpad scrolling is unaffected"),
            target: self, action: #selector(toggleReverse)
        )
        reverseCheck.setAccessibilityHelp(L10n.tr("反转外接鼠标的垂直滚轮方向。", "Reverse the vertical scroll direction of external mice."))
        inner.addArrangedSubview(reverseCheck)
        UIStyle.fillWidth(reverseCheck, in: inner)

        let sep = separatorView()
        inner.addArrangedSubview(sep)
        UIStyle.fillWidth(sep, in: inner)

        // 平滑滚动
        smoothCheck = UIStyle.switchRow(
            L10n.tr("启用流畅滚动", "Enable smooth scrolling"),
            subtitle: L10n.tr("把离散滚轮刻度转换成触控板般的惯性滑动", "Convert discrete wheel ticks into trackpad-like momentum scrolling"),
            target: self, action: #selector(toggleSmooth)
        )
        smoothCheck.setAccessibilityHelp(L10n.tr("把离散滚动转换为平滑惯性滚动。", "Convert discrete scrolling into smooth momentum scrolling."))
        inner.addArrangedSubview(smoothCheck)
        UIStyle.fillWidth(smoothCheck, in: inner)

        let sep2 = separatorView()
        inner.addArrangedSubview(sep2)
        UIStyle.fillWidth(sep2, in: inner)

        let stepRow = UIStyle.hStack(spacing: UIStyle.Metrics.sp8)
        let stepLabelStack = UIStyle.vStack(spacing: UIStyle.Metrics.sp2)
        stepLabelStack.addArrangedSubview(UIStyle.controlLabel(L10n.tr("最短滚动步长", "Minimum Scroll Step")))
        stepLabelStack.addArrangedSubview(UIStyle.label(
            L10n.tr("控制单次滚轮触发的滑动距离（5–300）", "Controls distance per scroll tick (5–300)"),
            font: UIStyle.Text.caption(),
            color: UIStyle.Palette.textSecondary
        ))
        stepRow.addArrangedSubview(stepLabelStack)
        stepRow.addArrangedSubview(UIStyle.spacer())

        stepSlider = UIStyle.slider(value: config.scroll.minStep, min: 5, max: 300, target: self, action: #selector(stepSliderChanged))
        stepRow.addArrangedSubview(stepSlider)

        stepField = UIStyle.numberField(config.scroll.minStep, target: self, action: #selector(stepFieldChanged))
        stepField.setAccessibilityLabel(L10n.tr("最短滚动步长数值", "Minimum scroll step value"))
        stepField.setAccessibilityHelp(L10n.tr("输入 5 到 300 之间的数值。", "Enter a value from 5 to 300."))
        stepRow.addArrangedSubview(stepField)

        stepStepper = NSStepper()
        stepStepper.controlSize = .small
        stepStepper.minValue = 5
        stepStepper.maxValue = 300
        stepStepper.increment = 5
        stepStepper.valueWraps = false
        stepStepper.doubleValue = config.scroll.minStep
        stepStepper.target = self
        stepStepper.action = #selector(stepStepperChanged)
        stepRow.addArrangedSubview(stepStepper)

        inner.addArrangedSubview(stepRow)
        UIStyle.fillWidth(stepRow, in: inner)

        let mouseCard = cardBox(containing: inner)
        stack.addArrangedSubview(mouseCard)
        UIStyle.fillWidth(mouseCard, in: stack)
    }
}
