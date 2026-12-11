import AppKit
import AVFoundation
import SharedCore

extension SettingsWindowController {
    func buildPresenceTab(tabView: NSTabView) {
        // ========== Tab 6: 人脸看守 ==========
        let stack = UIStyle.makeTab(tabView, identifier: "presence", label: L10n.tr("人脸", "Presence"))

        stack.addArrangedSubview(
            sectionHeader(
                L10n.tr("人脸看守", "Presence Watch"),
                subtitle: L10n.tr("本地 AI 检测人脸：离开自动锁屏，纯本机处理，不联网不存图", "On-device face detection: auto-lock when you leave, never leaves your Mac"),
                symbol: "person.crop.circle.badge.checkmark",
                tint: UIStyle.Palette.Category.presence
            )
        )

        let cameraCard = permissionStatusCard(
            name: L10n.tr("摄像头 / Camera", "Camera"),
            purpose: L10n.tr("用于本地人脸在场检测，画面只进内存做矩形检测，不保存不上传。", "Used only for on-device presence detection; frames stay in memory, never saved or uploaded."),
            granted: PermissionManager.isCameraTrusted,
            settingsKey: "camera"
        )
        stack.addArrangedSubview(cameraCard)
        UIStyle.fillWidth(cameraCard, in: stack)

        let inner = UIStyle.vStack(spacing: UIStyle.Metrics.sp10)

        presenceCheck = UIStyle.switchRow(
            L10n.tr("离开自动锁屏", "Auto-Lock When Away"),
            subtitle: L10n.tr("键鼠无操作超时后短暂唤醒摄像头确认，无人则自动锁屏", "Briefly checks the camera after keyboard/mouse idle and locks if empty"),
            target: self, action: #selector(togglePresence)
        )
        presenceCheck.setAccessibilityHelp(L10n.tr("开启后感应键鼠空闲,超时才短暂开摄像头确认,无人则自动锁屏。", "When on, watches for keyboard/mouse idle, briefly confirms with the camera, and locks if no one is there."))
        inner.addArrangedSubview(presenceCheck)
        UIStyle.fillWidth(presenceCheck, in: inner)

        presenceStatusHint = UIStyle.hint("")
        inner.addArrangedSubview(presenceStatusHint)
        UIStyle.fillWidth(presenceStatusHint, in: inner)

        let sep1 = separatorView()
        inner.addArrangedSubview(sep1)
        UIStyle.fillWidth(sep1, in: inner)

        // 1) 无操作多少秒后开始检测
        presenceLockStepper = makePresenceStepper(min: 3, max: 30, increment: 1, defaultValue: 8, action: #selector(presenceLockChanged))
        let lockRow = UIStyle.hStack(spacing: UIStyle.Metrics.sp8)
        lockRow.addArrangedSubview(UIStyle.controlLabel(L10n.tr("无操作多久后检测", "Idle Before Checking")))
        lockRow.addArrangedSubview(UIStyle.spacer())
        presenceLockValueLabel = UIStyle.valueLabel("8s", width: 42)
        lockRow.addArrangedSubview(presenceLockValueLabel)
        lockRow.addArrangedSubview(presenceLockStepper)
        inner.addArrangedSubview(lockRow)
        UIStyle.fillWidth(lockRow, in: inner)

        let sepT1 = separatorView()
        inner.addArrangedSubview(sepT1)
        UIStyle.fillWidth(sepT1, in: inner)

        // 2) 确认有人后多久复查(检测间隔)
        presenceConfirmStepper = makePresenceStepper(min: 10, max: 300, increment: 10, defaultValue: 60, action: #selector(presenceConfirmChanged))
        let confirmRow = UIStyle.hStack(spacing: UIStyle.Metrics.sp8)
        confirmRow.addArrangedSubview(UIStyle.controlLabel(L10n.tr("复查检测间隔", "Recheck Interval")))
        confirmRow.addArrangedSubview(UIStyle.spacer())
        presenceConfirmValueLabel = UIStyle.valueLabel("60s", width: 42)
        confirmRow.addArrangedSubview(presenceConfirmValueLabel)
        confirmRow.addArrangedSubview(presenceConfirmStepper)
        inner.addArrangedSubview(confirmRow)
        UIStyle.fillWidth(confirmRow, in: inner)

        let sepT2 = separatorView()
        inner.addArrangedSubview(sepT2)
        UIStyle.fillWidth(sepT2, in: inner)

        // 3) 宽限期
        presenceGraceStepper = makePresenceStepper(min: 5, max: 60, increment: 5, defaultValue: 15, action: #selector(presenceGraceChanged))
        let graceRow = UIStyle.hStack(spacing: UIStyle.Metrics.sp8)
        graceRow.addArrangedSubview(UIStyle.controlLabel(L10n.tr("开启 / 解锁后宽限", "Grace After Unlock")))
        graceRow.addArrangedSubview(UIStyle.spacer())
        presenceGraceValueLabel = UIStyle.valueLabel("15s", width: 42)
        graceRow.addArrangedSubview(presenceGraceValueLabel)
        graceRow.addArrangedSubview(presenceGraceStepper)
        inner.addArrangedSubview(graceRow)
        UIStyle.fillWidth(graceRow, in: inner)

        let sep2 = separatorView()
        inner.addArrangedSubview(sep2)
        UIStyle.fillWidth(sep2, in: inner)

        presenceStrangerCheck = UIStyle.switchRow(
            L10n.tr("陌生人也锁屏", "Lock on Unfamiliar Faces"),
            subtitle: L10n.tr("看到人但不是主人脸也会锁屏，需先注册主人脸（特征仅存本机）", "Locks if the detected face doesn't match the enrolled owner (stored on-device)"),
            target: self, action: #selector(togglePresenceStranger)
        )
        presenceStrangerCheck.setAccessibilityHelp(L10n.tr("开启后,摄像头看到人但不是主人脸也会锁屏。只认「是主人/不是主人」,不识别具体是谁,特征只存本机。", "When on, a face that doesn't match the owner also locks the screen. It only answers owner-or-not, never identifies who; the feature vector stays on your Mac."))
        inner.addArrangedSubview(presenceStrangerCheck)
        UIStyle.fillWidth(presenceStrangerCheck, in: inner)

        let strangerRow = UIStyle.hStack(spacing: UIStyle.Metrics.sp10)
        presenceOwnerStatusLabel = UIStyle.hint("")
        strangerRow.addArrangedSubview(presenceOwnerStatusLabel)
        strangerRow.addArrangedSubview(UIStyle.spacer())
        presenceEnrollButton = UIStyle.secondaryButton(L10n.tr("注册主人脸", "Enroll Owner"), symbol: "person.badge.plus", target: self, action: #selector(enrollOwnerFace))
        strangerRow.addArrangedSubview(presenceEnrollButton)
        inner.addArrangedSubview(strangerRow)
        UIStyle.fillWidth(strangerRow, in: inner)

        let sep3 = separatorView()
        inner.addArrangedSubview(sep3)
        UIStyle.fillWidth(sep3, in: inner)

        presenceSaveCheck = UIStyle.switchRow(
            L10n.tr("锁屏前保存摄像头快照", "Save Snapshot Before Locking"),
            subtitle: L10n.tr("仅排查误锁用，保存在配置目录的 Presence-cap 文件夹内", "Debug only — saved in the local Presence-cap folder next to config"),
            target: self, action: #selector(togglePresenceSave)
        )
        presenceSaveCheck.setAccessibilityHelp(L10n.tr("确认无人并即将锁屏时,把那刻画面存到本机 presence-cap 目录,方便核对当时是否真的没人。只留本机,可随时删除。", "When a lock is about to happen, save that frame to the local presence-cap folder to verify whether anyone was really there. Stays on your Mac; feel free to delete."))
        inner.addArrangedSubview(presenceSaveCheck)
        UIStyle.fillWidth(presenceSaveCheck, in: inner)

        let card = cardBox(containing: inner)
        stack.addArrangedSubview(card)
        UIStyle.fillWidth(card, in: stack)

        let note = UIStyle.hint(
            L10n.tr(
            "说明：无操作满检测时间后开摄像头确认；确认有人且仍无操作，按复查间隔复查；任意键鼠操作会重置计时。锁屏后须输密码或 Touch ID 解锁，录屏占用摄像头时自动让路。",
            "After idle past the check delay, the camera confirms presence and rechecks on interval while idle; any input resets the timer. Unlock requires password or Touch ID; yields while screen recording uses the camera."
        ))
        stack.addArrangedSubview(note)
        UIStyle.fillWidth(note, in: stack)
    }

    func reloadPresenceControls() {
        let pc = config.presence
        presenceCheck.state = pc.enabled ? .on : .off
        presenceLockStepper.doubleValue = pc.lockAfterSeconds
        presenceLockValueLabel.stringValue = "\(Int(pc.lockAfterSeconds))s"
        presenceConfirmStepper.doubleValue = pc.confirmAfterSeconds
        presenceConfirmValueLabel.stringValue = "\(Int(pc.confirmAfterSeconds))s"
        presenceGraceStepper.doubleValue = pc.gracePeriod
        presenceGraceValueLabel.stringValue = "\(Int(pc.gracePeriod))s"
        presenceSaveCheck.state = pc.saveCaptureOnLock ? .on : .off
        presenceStrangerCheck.state = pc.strangerLockEnabled ? .on : .off
        updateOwnerStatusLabel()
        updatePresenceControlsEnabled()
        refreshPresenceStatus()
    }

    /// 人脸时间参数统一用上下步进器,不用滑杆
    private func makePresenceStepper(
        min: Double,
        max: Double,
        increment: Double,
        defaultValue: Double,
        action: Selector
    ) -> NSStepper {
        let stepper = NSStepper()
        stepper.minValue = min
        stepper.maxValue = max
        stepper.increment = increment
        stepper.doubleValue = defaultValue
        stepper.valueWraps = false
        stepper.controlSize = .small
        stepper.target = self
        stepper.action = action
        stepper.setAccessibilityLabel(L10n.tr("上下选择秒数", "Adjust seconds"))
        return stepper
    }

    func updatePresenceControlsEnabled() {
        let on = presenceCheck.state == .on
        let enrolling = PresenceMonitor.shared.isEnrolling
        presenceLockStepper.isEnabled = on
        presenceConfirmStepper.isEnabled = on
        presenceGraceStepper.isEnabled = on
        // 注册中锁定开关,避免中途改配置把看守状态机搞乱
        presenceCheck.isEnabled = !enrolling
        presenceStrangerCheck.isEnabled = !enrolling
        presenceSaveCheck.isEnabled = !enrolling
    }

    func refreshPresenceStatus() {
        Task { @MainActor in
            let t = PresenceMonitor.shared.statusText()
            self.presenceStatusHint.stringValue = t
            let s = PermissionManager.cameraStatusText()
            if !s.ok, self.config.presence.enabled {
                self.presenceStatusHint.stringValue = t + " · " + s.text
            }
            self.presenceStatusHint.textColor = PresenceMonitor.shared.isMonitoring ? NSColor.systemGreen : NSColor.secondaryLabelColor
        }
    }

    @objc func togglePresence(_ sender: UIStyle.SwitchRow) {
        let on = sender.state == .on
        if on {
            switch AVCaptureDevice.authorizationStatus(for: .video) {
            case .notDetermined:
                AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                    DispatchQueue.main.async {
                        guard let self = self else { return }
                        if granted {
                            self.config.presence.enabled = true
                            self.save()
                            Task { @MainActor in PresenceMonitor.shared.start(grace: self.config.presence.gracePeriod) }
                        } else {
                            self.presenceCheck.state = .off
                        }
                        self.updatePresenceControlsEnabled()
                        self.refreshPresenceStatus()
                    }
                }
                updatePresenceControlsEnabled()
                return
            case .denied, .restricted:
                sender.state = .off
                PermissionManager.openCameraSettings()
                refreshPresenceStatus()
                updatePresenceControlsEnabled()
                return
            case .authorized:
                break
            @unknown default:
                break
            }
        }
        config.presence.enabled = on
        save()
        Task { @MainActor in PresenceMonitor.shared.refresh() }
        updatePresenceControlsEnabled()
        refreshPresenceStatus()
    }

    @objc func presenceLockChanged(_ sender: NSStepper) {
        config.presence.lockAfterSeconds = sender.doubleValue
        presenceLockValueLabel.stringValue = "\(Int(sender.doubleValue))s"
        save()
    }

    @objc func presenceConfirmChanged(_ sender: NSStepper) {
        config.presence.confirmAfterSeconds = sender.doubleValue
        presenceConfirmValueLabel.stringValue = "\(Int(sender.doubleValue))s"
        save()
    }

    @objc func presenceGraceChanged(_ sender: NSStepper) {
        config.presence.gracePeriod = sender.doubleValue
        presenceGraceValueLabel.stringValue = "\(Int(sender.doubleValue))s"
        save()
    }

    @objc func togglePresenceSave(_ sender: UIStyle.SwitchRow) {
        config.presence.saveCaptureOnLock = sender.state == .on
        save()
    }

    @objc func togglePresenceStranger(_ sender: UIStyle.SwitchRow) {
        let on = sender.state == .on
        if on {
            // 开陌生人锁必须先有主人脸,否则开了也形同虚设
            guard config.presence.ownerFaceprint != nil else {
                sender.state = .off
                presenceOwnerStatusLabel.stringValue = L10n.tr(
                    "请先点「注册主人脸」,注册成功后再开此开关。",
                    "Enroll your face first, then turn this on."
                )
                return
            }
            switch AVCaptureDevice.authorizationStatus(for: .video) {
            case .denied, .restricted:
                sender.state = .off
                PermissionManager.openCameraSettings()
                return
            default:
                break
            }
        }
        config.presence.strangerLockEnabled = on
        save()
        updateOwnerStatusLabel()
    }

    @objc func enrollOwnerFace(_ sender: NSButton) {
        guard AVCaptureDevice.authorizationStatus(for: .video) == .authorized else {
            if AVCaptureDevice.authorizationStatus(for: .video) == .notDetermined {
                AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                    DispatchQueue.main.async { if granted { self?.enrollOwnerFace(sender) } }
                }
            } else {
                PermissionManager.openCameraSettings()
            }
            return
        }
        presenceEnrollButton.isEnabled = false
        presenceOwnerStatusLabel.stringValue = L10n.tr(
            "请正脸看镜头,保持光线充足,采集中…",
            "Look at the camera in good light, capturing…"
        )
        Task { @MainActor in
            PresenceMonitor.shared.startEnroll(
                progress: { [weak self] done, total in
                    self?.presenceOwnerStatusLabel.stringValue = L10n.tr(
                        "采集中 \(done)/\(total)…请正脸看镜头",
                        "Capturing \(done)/\(total)… look at the camera"
                    )
                },
                completion: { [weak self] ok in
                    guard let self else { return }
                    // 重读磁盘配置(注册结果由看守写入),再刷新界面
                    self.config = AppConfig.load()
                    self.presenceEnrollButton.isEnabled = true
                    self.updateOwnerStatusLabel()
                    self.updatePresenceControlsEnabled()
                    self.refreshPresenceStatus()
                    if ok, self.config.presence.strangerLockEnabled == false {
                        // 注册成功但开关没开:提示可开,不擅自替用户打开
                        self.presenceOwnerStatusLabel.stringValue += L10n.tr(
                            "可打开「陌生人也锁屏」生效。",
                            " You can now turn on stranger lock."
                        )
                    }
                }
            )
        }
    }

    /// 主人脸注册状态行:未注册/已注册/注册中（状态用颜色表达，不往文案里塞 emoji）
    func updateOwnerStatusLabel() {
        let pc = config.presence
        if pc.ownerFaceprint != nil {
            presenceOwnerStatusLabel.stringValue = L10n.tr(
                "主人脸已注册(特征仅存本机)。想换人/换环境请重新注册。",
                "Owner face enrolled (stays on this Mac). Re-enroll to change person or lighting."
            )
            presenceOwnerStatusLabel.textColor = UIStyle.Palette.success
        } else if PresenceMonitor.shared.isEnrolling {
            // 注册中由进度回调驱动文字,这里不动
        } else {
            presenceOwnerStatusLabel.stringValue = L10n.tr(
                "未注册主人脸。陌生人锁需先注册,否则开了也不生效。",
                "No owner face yet. Stranger lock needs enrollment first."
            )
            presenceOwnerStatusLabel.textColor = UIStyle.Palette.textSecondary
        }
    }
}
