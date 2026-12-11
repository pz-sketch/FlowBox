import AppKit
import SharedCore
import os

extension SettingsWindowController {
    func buildAboutTab(tabView: NSTabView) {
        let stack = UIStyle.makeTab(tabView, identifier: "about", label: L10n.tr("关于", "About"), spacing: UIStyle.Metrics.sp16)

        // ========== 品牌区 ==========
        let hero = UIStyle.hStack(spacing: UIStyle.Metrics.sp16)

        // 外层承影、内层裁圆角，避免 masksToBounds=true 裁掉阴影
        let iconShadowBox = NSView()
        iconShadowBox.wantsLayer = true
        iconShadowBox.layer?.masksToBounds = false
        iconShadowBox.layer?.shadowColor = NSColor.black.cgColor
        iconShadowBox.layer?.shadowOpacity = 0.16
        iconShadowBox.layer?.shadowRadius = 10
        iconShadowBox.layer?.shadowOffset = NSSize(width: 0, height: -3)
        iconShadowBox.translatesAutoresizingMaskIntoConstraints = false
        iconShadowBox.widthAnchor.constraint(equalToConstant: 60).isActive = true
        iconShadowBox.heightAnchor.constraint(equalToConstant: 60).isActive = true

        let iconBox = NSView()
        iconBox.wantsLayer = true
        iconBox.layer?.cornerRadius = UIStyle.Metrics.radiusL
        iconBox.layer?.cornerCurve = .continuous
        iconBox.layer?.masksToBounds = true
        iconBox.translatesAutoresizingMaskIntoConstraints = false
        iconShadowBox.addSubview(iconBox)

        let iconView = NSImageView()
        if let appIcon = NSApp.applicationIconImage {
            iconView.image = appIcon
        } else if let img = NSImage(systemSymbolName: "sparkles.rectangle.stack.fill", accessibilityDescription: nil) {
            iconView.image = img
            iconView.contentTintColor = UIStyle.Palette.accent
            iconView.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 28, weight: .regular)
        }
        iconView.imageScaling = .scaleProportionallyUpOrDown
        iconView.translatesAutoresizingMaskIntoConstraints = false
        iconBox.addSubview(iconView)
        NSLayoutConstraint.activate([
            iconBox.leadingAnchor.constraint(equalTo: iconShadowBox.leadingAnchor),
            iconBox.trailingAnchor.constraint(equalTo: iconShadowBox.trailingAnchor),
            iconBox.topAnchor.constraint(equalTo: iconShadowBox.topAnchor),
            iconBox.bottomAnchor.constraint(equalTo: iconShadowBox.bottomAnchor),
            iconView.leadingAnchor.constraint(equalTo: iconBox.leadingAnchor, constant: 2),
            iconView.trailingAnchor.constraint(equalTo: iconBox.trailingAnchor, constant: -2),
            iconView.topAnchor.constraint(equalTo: iconBox.topAnchor, constant: 2),
            iconView.bottomAnchor.constraint(equalTo: iconBox.bottomAnchor, constant: -2),
        ])
        hero.addArrangedSubview(iconShadowBox)

        let titleStack = UIStyle.vStack(spacing: UIStyle.Metrics.sp4)
        let nameRow = UIStyle.hStack(spacing: UIStyle.Metrics.sp8)
        nameRow.addArrangedSubview(UIStyle.label("FlowBox", font: UIStyle.Text.hero(.bold), color: UIStyle.Palette.text))
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.0"
        nameRow.addArrangedSubview(UIStyle.badge("v\(version)"))
        titleStack.addArrangedSubview(nameRow)
        titleStack.addArrangedSubview(UIStyle.label(
            L10n.tr("极简 macOS 工具箱 — 轻量 · 高效 · 不打扰", "Minimal macOS Toolbox — Lightweight · Efficient · Unobtrusive"),
            font: UIStyle.Text.body(), color: UIStyle.Palette.textSecondary))
        titleStack.addArrangedSubview(UIStyle.label(
            "net.ai2048.flowbox",
            font: UIStyle.Text.mono(10.5), color: UIStyle.Palette.textTertiary))
        hero.addArrangedSubview(titleStack)
        hero.addArrangedSubview(UIStyle.spacer())
        let heroCard = cardBox(containing: hero)
        stack.addArrangedSubview(heroCard)
        UIStyle.fillWidth(heroCard, in: stack)

        // ========== 界面语言 ==========
        let langRow = UIStyle.hStack(spacing: UIStyle.Metrics.sp12)
        langRow.addArrangedSubview(UIStyle.iconChip(symbol: "globe", size: 30, tint: UIStyle.Palette.Category.about, pointSize: 14, solid: true))
        let langTextStack = UIStyle.vStack(spacing: UIStyle.Metrics.sp2)
        langTextStack.addArrangedSubview(UIStyle.label(
            L10n.tr("界面语言", "Language"),
            font: UIStyle.Text.body(.semibold), color: UIStyle.Palette.text))
        langTextStack.addArrangedSubview(UIStyle.label(
            L10n.tr("切换后重启应用即可生效", "Restart FlowBox to apply language changes"),
            font: UIStyle.Text.caption(), color: UIStyle.Palette.textSecondary))
        langRow.addArrangedSubview(langTextStack)
        langRow.addArrangedSubview(UIStyle.spacer())

        let langPop = NSPopUpButton(frame: .zero, pullsDown: false)
        langPop.translatesAutoresizingMaskIntoConstraints = false
        langPop.addItems(withTitles: [L10n.tr("跟随系统", "Follow System"), "中文", "English"])
        let current = AppConfig.load().language
        if current == "en" { langPop.selectItem(at: 2) } else if current == "zh" { langPop.selectItem(at: 1) } else { langPop.selectItem(at: 0) }
        langPop.target = self
        langPop.action = #selector(languageChanged(_:))
        langPop.controlSize = .small
        langPop.font = UIStyle.Text.body()
        langPop.widthAnchor.constraint(greaterThanOrEqualToConstant: 120).isActive = true
        langRow.addArrangedSubview(langPop)

        let langCard = cardBox(containing: langRow)
        stack.addArrangedSubview(langCard)
        UIStyle.fillWidth(langCard, in: stack)

        // ========== 功能一览 ==========
        stack.addArrangedSubview(sectionHeader(
            L10n.tr("功能一览", "Features"),
            subtitle: L10n.tr("为 Finder 与日常创作流程做小而美的增强", "Small, refined enhancements for Finder and daily workflows"),
            symbol: "sparkles",
            tint: UIStyle.Palette.Category.about
        ))
        let featInner = UIStyle.vStack(spacing: UIStyle.Metrics.sp8)
        let features: [(String, NSColor, String, String)] = [
            ("list.bullet.indent", UIStyle.Palette.Category.menu, L10n.tr("右键增强", "Finder Menu"), L10n.tr("复制路径 · 终端打开 · 返回上级 · 新建文件模板", "Copy path · Open in Terminal · Enclosing folder · File templates")),
            ("computermouse.fill", UIStyle.Palette.Category.mouse, L10n.tr("鼠标增强", "Mouse"), L10n.tr("外接鼠标滚轮反向 · 平滑惯性滚动", "Reverse wheel · Smooth inertial scrolling")),
            ("camera.viewfinder", UIStyle.Palette.Category.screenshot, L10n.tr("框选截图", "Screenshot"), L10n.tr("画笔 · 形状 · 马赛克 · 文字 · 本地 OCR 识别", "Pen · Shapes · Mosaic · Text · On-device OCR")),
            ("record.circle", UIStyle.Palette.Category.recording, L10n.tr("全屏录屏", "Recording"), L10n.tr("系统声音 · 麦克风 · 摄像头画中画 · 转 GIF", "System audio · Mic · Camera PiP · Export GIF")),
            ("person.crop.circle.badge.checkmark", UIStyle.Palette.Category.presence, L10n.tr("人脸看守", "Presence Watch"), L10n.tr("本地离线检测，离开或陌生人靠近自动锁屏", "On-device detection; auto-locks when away")),
            ("shield.lefthalf.filled", UIStyle.Palette.neutralTint, L10n.tr("去除隔离", "De-Quarantine"), L10n.tr("拖入 .app / .dmg / .pkg 一键清理 quarantine", "Drop .app / .dmg / .pkg to clear quarantine")),
            ("menubar.rectangle", UIStyle.Palette.Category.template, L10n.tr("菜单栏收纳", "Menu Bar"), L10n.tr("收纳被刘海或空间挤掉的菜单栏图标", "Collapse overflow icons behind the notch")),
        ]
        for (idx, item) in features.enumerated() {
            let (sym, tint, name, desc) = item
            let row = UIStyle.hStack(spacing: UIStyle.Metrics.sp10)
            row.addArrangedSubview(UIStyle.iconChip(symbol: sym, size: 22, tint: tint, pointSize: 10.5, solid: true))
            let nameLabel = UIStyle.label(name, font: UIStyle.Text.body(.semibold), color: UIStyle.Palette.text)
            nameLabel.widthAnchor.constraint(equalToConstant: 82).isActive = true
            row.addArrangedSubview(nameLabel)
            let descLabel = UIStyle.label(desc, font: UIStyle.Text.caption(), color: UIStyle.Palette.textSecondary)
            descLabel.lineBreakMode = .byTruncatingTail
            row.addArrangedSubview(descLabel)
            featInner.addArrangedSubview(row)
            UIStyle.fillWidth(row, in: featInner)
            if idx < features.count - 1 {
                let sep = UIStyle.hairline()
                featInner.addArrangedSubview(sep)
                UIStyle.fillWidth(sep, in: featInner)
            }
        }
        let featCard = cardBox(containing: featInner)
        stack.addArrangedSubview(featCard)
        UIStyle.fillWidth(featCard, in: stack)

        // ========== 链接与支持 ==========
        stack.addArrangedSubview(sectionHeader(
            L10n.tr("数据与支持", "Data & Support"),
            subtitle: L10n.tr("快速访问配置、日志与诊断信息", "Quick access to config, logs, and diagnostics"),
            symbol: "folder.badge.gearshape",
            tint: UIStyle.Palette.Category.menu
        ))
        let linkInner = UIStyle.vStack(spacing: UIStyle.Metrics.sp10)
        let btnRow = UIStyle.hStack(spacing: UIStyle.Metrics.sp8)
        btnRow.addArrangedSubview(UIStyle.secondaryButton(
            L10n.tr("打开配置文件夹", "Open Config Folder"), symbol: "folder",
            target: self, action: #selector(openConfigFolder)))
        btnRow.addArrangedSubview(UIStyle.secondaryButton(
            L10n.tr("打开日志", "Open Logs"), symbol: "doc.text",
            target: self, action: #selector(openLogFolder)))
        btnRow.addArrangedSubview(UIStyle.secondaryButton(
            L10n.tr("复制版本信息", "Copy Version"), symbol: "doc.on.doc",
            target: self, action: #selector(copyVersionInfo)))
        linkInner.addArrangedSubview(btnRow)
        let pathHint = UIStyle.hint(
            L10n.tr("配置文件位于 ~/Library/Application Support/FlowBox/  ·  日志在 /tmp/flowbox-*.log", "Config in ~/Library/Application Support/FlowBox/  ·  Logs in /tmp/flowbox-*.log"))
        linkInner.addArrangedSubview(pathHint)
        UIStyle.fillWidth(pathHint, in: linkInner)
        let linkCard = cardBox(containing: linkInner)
        stack.addArrangedSubview(linkCard)
        UIStyle.fillWidth(linkCard, in: stack)

        // ========== 版权 ==========
        let copyright = UIStyle.label(
            L10n.tr("© 2026 FlowBox  ·  Crafted with care for macOS 13+  ·  保持简洁，保持高效", "© 2026 FlowBox  ·  Crafted with care for macOS 13+  ·  Keep it simple, keep it efficient"),
            font: UIStyle.Text.footnote(), color: UIStyle.Palette.textTertiary)
        copyright.alignment = .center
        stack.addArrangedSubview(copyright)
        UIStyle.fillWidth(copyright, in: stack)
    }

    @objc private func openConfigFolder() {
        NSWorkspace.shared.open(ConfigStore.configURL.deletingLastPathComponent())
    }

    @objc private func openLogFolder() {
        NSWorkspace.shared.open(URL(fileURLWithPath: "/tmp"))
    }

    @objc private func languageChanged(_ sender: NSPopUpButton) {
        let idx = sender.indexOfSelectedItem
        let val = idx == 1 ? "zh" : idx == 2 ? "en" : "system"
        var cfg = AppConfig.load()
        cfg.language = val
        cfg.write()
        L10n.cachedLanguage = AppLanguage(rawValue: val) ?? .system
        let alert = NSAlert()
        alert.messageText = L10n.tr("语言已切换", "Language Changed")
        alert.informativeText = L10n.tr("将自动重启以应用新语言。", "FlowBox will restart automatically to apply the new language.")
        alert.addButton(withTitle: L10n.tr("立即重启", "Restart Now"))
        alert.addButton(withTitle: L10n.tr("稍后", "Later"))
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn {
            relaunchApp()
        }
    }

    private func relaunchApp() {
        let url = Bundle.main.bundleURL
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/bin/sh")
        proc.arguments = ["-c", "sleep 0.5; open \"" + url.path + "\""]
        try? proc.run()
        NSApp.terminate(nil)
    }

    @objc private func copyVersionInfo() {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.0"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? version
        let info = "FlowBox \(version) (\(build)) - net.ai2048.flowbox - macOS \(ProcessInfo.processInfo.operatingSystemVersionString)"
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(info, forType: .string)
        NSSound(named: .init("Pop"))?.play()
    }
}
