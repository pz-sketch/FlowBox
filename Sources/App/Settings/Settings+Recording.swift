import AppKit
import AVFoundation
import SharedCore
import Carbon.HIToolbox
import os

extension SettingsWindowController {
    func buildRecordingTab(tabView: NSTabView) {
        let stack = UIStyle.makeTab(tabView, identifier: "recording", label: L10n.tr("录屏", "Recording"))

        stack.addArrangedSubview(sectionHeader(
            L10n.tr("全屏录屏", "Screen Recording"),
            subtitle: L10n.tr("录制主显示器全屏画面 + 系统声音 / 麦克风，保存为桌面 .mov", "Record main display + system audio / mic, save .mov to Desktop"),
            symbol: "record.circle",
            tint: UIStyle.Palette.Category.recording
        ))

        let permissionsCard = permissionSummaryCard([
            (L10n.tr("屏幕录制", "Screen Recording"), PermissionManager.isScreenCaptureTrusted, "screenCapture"),
            (L10n.tr("摄像头", "Camera"), AVCaptureDevice.authorizationStatus(for: .video) == .authorized, "camera"),
            (L10n.tr("麦克风", "Microphone"), AVCaptureDevice.authorizationStatus(for: .audio) == .authorized, "microphone")
        ])
        stack.addArrangedSubview(permissionsCard)
        UIStyle.fillWidth(permissionsCard, in: stack)

        // ===== 录制与音频卡片 =====
        let audioInner = UIStyle.vStack(spacing: UIStyle.Metrics.sp10)

        let hotkeyRow = UIStyle.hStack(spacing: UIStyle.Metrics.sp10)
        let hotkeyLabelStack = UIStyle.vStack(spacing: UIStyle.Metrics.sp2)
        hotkeyLabelStack.addArrangedSubview(UIStyle.controlLabel(L10n.tr("录屏快捷键", "Recording Hotkey")))
        recHotKeyHint = UIStyle.label("", font: UIStyle.Text.caption(), color: UIStyle.Palette.danger)
        hotkeyLabelStack.addArrangedSubview(recHotKeyHint)
        hotkeyRow.addArrangedSubview(hotkeyLabelStack)
        hotkeyRow.addArrangedSubview(UIStyle.spacer())

        recRecorder = HotKeyRecorder()
        recRecorder.setAccessibilityLabel(L10n.tr("录屏快捷键录制器", "Recording hotkey recorder"))
        recRecorder.placeholderString = L10n.tr("点击录制", "Click to record")
        recRecorder.onChange = { [weak self] code, mods in self?.applyRecHotKey(code: code, mods: mods) }
        hotkeyRow.addArrangedSubview(recRecorder)
        recRecorder.widthAnchor.constraint(equalToConstant: 132).isActive = true
        audioInner.addArrangedSubview(hotkeyRow)
        UIStyle.fillWidth(hotkeyRow, in: audioInner)

        let sepA1 = separatorView()
        audioInner.addArrangedSubview(sepA1)
        UIStyle.fillWidth(sepA1, in: audioInner)

        recSystemAudioCheck = UIStyle.switchRow(
            L10n.tr("录制系统声音", "System Audio"),
            subtitle: L10n.tr("同步采集电脑播放的声音并跟随画面", "Capture system playback audio alongside video"),
            target: self, action: #selector(toggleRecSystemAudio)
        )
        audioInner.addArrangedSubview(recSystemAudioCheck)
        UIStyle.fillWidth(recSystemAudioCheck, in: audioInner)

        let sepA2 = separatorView()
        audioInner.addArrangedSubview(sepA2)
        UIStyle.fillWidth(sepA2, in: audioInner)

        recMicCheck = UIStyle.switchRow(
            L10n.tr("录制麦克风", "Microphone"),
            subtitle: L10n.tr("将人声解说混入视频，无需人声时可关闭", "Mix microphone voice into the recording"),
            target: self, action: #selector(toggleRecMic)
        )
        recMicCheck.setAccessibilityHelp(L10n.tr("将麦克风声音录入视频。", "Record microphone audio into the video."))
        audioInner.addArrangedSubview(recMicCheck)
        UIStyle.fillWidth(recMicCheck, in: audioInner)

        let audioCard = cardBox(containing: audioInner)
        stack.addArrangedSubview(audioCard)
        UIStyle.fillWidth(audioCard, in: stack)

        // ===== 摄像头画中画卡片 =====
        let camInner = UIStyle.vStack(spacing: UIStyle.Metrics.sp10)

        recCameraCheck = UIStyle.switchRow(
            L10n.tr("叠加摄像头画中画", "Camera Picture-in-Picture"),
            subtitle: L10n.tr("录前与录中均可拖动位置并自动记忆，合成进最终 .mov", "Draggable before and during recording; position is remembered"),
            target: self, action: #selector(toggleRecCamera)
        )
        recCameraCheck.setAccessibilityHelp(L10n.tr("将可拖动的摄像头画中画合成到录屏中。", "Composite a draggable camera picture-in-picture into the recording."))
        camInner.addArrangedSubview(recCameraCheck)
        UIStyle.fillWidth(recCameraCheck, in: camInner)

        let sepC1 = separatorView()
        camInner.addArrangedSubview(sepC1)
        UIStyle.fillWidth(sepC1, in: camInner)

        let camRow = UIStyle.hStack(spacing: UIStyle.Metrics.sp10)
        camRow.addArrangedSubview(UIStyle.controlLabel(L10n.tr("画中画宽度", "PiP Width")))
        camRow.addArrangedSubview(UIStyle.spacer())
        recCameraWidthSlider = UIStyle.slider(value: 220, min: 120, max: 360, target: self, action: #selector(cameraWidthChanged))
        recCameraWidthSlider.setAccessibilityLabel(L10n.tr("画中画宽度", "Picture-in-picture width"))
        recCameraWidthSlider.setAccessibilityHelp(L10n.tr("调整摄像头画中画宽度。", "Adjust the camera picture-in-picture width."))
        camRow.addArrangedSubview(recCameraWidthSlider)
        recCameraWidthLabel = UIStyle.valueLabel("220 px", width: 52)
        camRow.addArrangedSubview(recCameraWidthLabel)
        camInner.addArrangedSubview(camRow)
        UIStyle.fillWidth(camRow, in: camInner)

        let sepC2 = separatorView()
        camInner.addArrangedSubview(sepC2)
        UIStyle.fillWidth(sepC2, in: camInner)

        recCameraCircleCheck = UIStyle.switchRow(
            L10n.tr("圆形裁切", "Circular Crop"),
            target: self, action: #selector(toggleCameraCircle)
        )
        camInner.addArrangedSubview(recCameraCircleCheck)
        UIStyle.fillWidth(recCameraCircleCheck, in: camInner)

        let sepC3 = separatorView()
        camInner.addArrangedSubview(sepC3)
        UIStyle.fillWidth(sepC3, in: camInner)

        recCameraMirrorCheck = UIStyle.switchRow(
            L10n.tr("水平镜像", "Mirror Horizontally"),
            subtitle: L10n.tr("前置摄像头常用", "Recommended for front-facing cameras"),
            target: self, action: #selector(toggleCameraMirror)
        )
        camInner.addArrangedSubview(recCameraMirrorCheck)
        UIStyle.fillWidth(recCameraMirrorCheck, in: camInner)

        let camCard = cardBox(containing: camInner)
        stack.addArrangedSubview(camCard)
        UIStyle.fillWidth(camCard, in: stack)

        let tip = UIStyle.hint(
            L10n.tr("按快捷键或菜单栏「录屏」开始（3 秒倒计时），顶部控制条可停止并保存到桌面；菜单栏「录屏转 GIF…」可将 .mov/.mp4 转为 GIF。", "Start via hotkey or menu bar (3s countdown), stop from the top bar to save to Desktop. Use \"Recording → GIF…\" in the menu bar to convert videos.")
        )
        stack.addArrangedSubview(tip)
        UIStyle.fillWidth(tip, in: stack)
    }
}
