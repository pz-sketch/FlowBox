import AppKit
import SharedCore
import Carbon.HIToolbox
import os

/// 快捷键录制框:点击进入录制,按下组合键生效,Esc 取消,点击别处恢复原值
final class HotKeyRecorder: NSTextField {

    private final class CenteredCell: NSTextFieldCell {
        override func drawingRect(forBounds rect: NSRect) -> NSRect {
            var r = super.drawingRect(forBounds: rect)
            let size = cellSize(forBounds: rect)
            let dy = floor((rect.height - size.height) / 2)
            if dy > 0 {
                r.origin.y += dy
                r.size.height -= dy
            }
            return r
        }
    }

    override class var cellClass: AnyClass? {
        get { CenteredCell.self }
        set {}
    }

    private var isHovered = false { didSet { if oldValue != isHovered { updateBorder(accent: recording) } } }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        styleField()
    }
    required init?(coder: NSCoder) { super.init(coder: coder); styleField() }

    override var intrinsicContentSize: NSSize {
        var s = super.intrinsicContentSize
        s.height = max(s.height, UIStyle.Metrics.controlHeight)
        return s
    }

    func styleField() {
        wantsLayer = true
        layer?.cornerRadius = UIStyle.Metrics.radiusM
        layer?.cornerCurve = .continuous
        layer?.borderWidth = 1
        isBezeled = false
        isBordered = false
        drawsBackground = false
        isEditable = false
        isSelectable = false
        font = UIStyle.Text.mono(12, weight: .medium)
        textColor = UIStyle.Palette.text
        alignment = .center
        focusRingType = .none
        translatesAutoresizingMaskIntoConstraints = false
        heightAnchor.constraint(equalToConstant: UIStyle.Metrics.controlHeight).isActive = true
        updateBorder(accent: recording)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
            owner: self,
            userInfo: nil
        ))
    }

    override func mouseEntered(with event: NSEvent) { isHovered = true }
    override func mouseExited(with event: NSEvent) { isHovered = false }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateBorder(accent: recording)
    }

    var onChange: ((UInt32, UInt32) -> Void)?
    /// 当前已保存的组合键显示文本(录制前暂存)
    var savedName: String = ""

    private var recording = false

    override func becomeFirstResponder() -> Bool {
        let ok = super.becomeFirstResponder()
        if ok { startRecording() }
        return ok
    }

    override func resignFirstResponder() -> Bool {
        if recording {
            recording = false
            HotKeyCenter.shared.isPaused = false
            stringValue = savedName
            updateBorder(accent: false)
        }
        return super.resignFirstResponder()
    }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
    }

    override func keyDown(with event: NSEvent) {
        guard recording else {
            super.keyDown(with: event)
            return
        }
        if event.keyCode == 53 { // Esc 取消
            finishRecording(newValue: nil)
            return
        }
        var mods: UInt32 = 0
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if flags.contains(.command) { mods |= UInt32(cmdKey) }
        if flags.contains(.option) { mods |= UInt32(optionKey) }
        if flags.contains(.control) { mods |= UInt32(controlKey) }
        if flags.contains(.shift) { mods |= UInt32(shiftKey) }
        // 必须带修饰键(Shift 不算)或为 F 键,避免误占普通字符键
        let fKeyCodes: Set<Int> = [
            96, 97, 98, 100, 101, 103, 109, 111, 105, 107, 113, 106, 64, 79, 80,
            118, 120, 99, 122,
        ]
        let hasRealModifier = mods != 0 && mods != UInt32(shiftKey)
        guard hasRealModifier || (mods == 0 && fKeyCodes.contains(Int(event.keyCode))) else {
            NSSound.beep()
            return
        }
        let name = HotKeyCenter.comboName(keyCode: UInt32(event.keyCode), modifiers: mods)
        FlowLog.hotkey.info("HotKeyRecorder 录制: \(name, privacy: .public)")
        onChange?(UInt32(event.keyCode), mods)
        finishRecording(newValue: name)
    }

    private func updateBorder(accent: Bool) {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.borderColor = (accent ? UIStyle.Palette.accent : UIStyle.Palette.controlBorder).cgColor
            if accent {
                layer?.backgroundColor = UIStyle.Palette.accentFaint.cgColor
            } else if isHovered {
                layer?.backgroundColor = UIStyle.Palette.hoverFill.cgColor
            } else {
                layer?.backgroundColor = UIStyle.Palette.control.cgColor
            }
        }
        layer?.borderWidth = accent ? 1.5 : 1
        textColor = accent ? UIStyle.Palette.accent : UIStyle.Palette.text
    }

    private func startRecording() {
        guard !recording else { return }
        recording = true
        if !stringValue.isEmpty { savedName = stringValue }
        stringValue = L10n.tr("按下新快捷键…", "Press a new shortcut…")
        updateBorder(accent: true)
        HotKeyCenter.shared.isPaused = true
    }

    private func finishRecording(newValue: String?) {
        recording = false
        HotKeyCenter.shared.isPaused = false
        updateBorder(accent: false)
        if let v = newValue {
            savedName = v
            stringValue = v
        } else {
            stringValue = savedName
        }
        window?.makeFirstResponder(nil)
    }
}
