import AppKit
import AVFoundation
import SharedCore
import Carbon.HIToolbox
import os

/// 诊断日志:记录设置窗口的交互是否送达处理函数
func settingsDebugLog(_ message: String) {
    let url = URL(fileURLWithPath: "/tmp/flowbox-settings-debug.log")
    let line = "\(Date()) \(message)\n"
    if let data = line.data(using: .utf8) {
        if let handle = try? FileHandle(forWritingTo: url) {
            handle.seekToEndOfFile()
            handle.write(data)
            try? handle.close()
        } else {
            try? data.write(to: url)
        }
    }
}

/// 设置窗口:配置右键菜单显示项与新建文件模板,改动即时生效
/// 布局为分页式(Tab),避免单页过长
final class SettingsWindowController: NSObject, NSWindowDelegate {

    var window: SettingsWindow!
    var menuChecks: [String: UIStyle.SwitchRow] = [:]
    var listStack: NSStackView!
    var reverseCheck: UIStyle.SwitchRow!
    var smoothCheck: UIStyle.SwitchRow!
    var stepSlider: NSSlider!
    var stepField: NSTextField!
    var stepStepper: NSStepper!
    var hiderCheck: UIStyle.SwitchRow!
    var shotRecorder: HotKeyRecorder!
    var shotHotKeyHint: NSTextField!
    var penWell: NSColorWell!
    var penSlider: NSSlider!
    var penValueLabel: NSTextField!
    var mosaicSlider: NSSlider!
    var mosaicValueLabel: NSTextField!
    var recRecorder: HotKeyRecorder!
    var recHotKeyHint: NSTextField!
    var recSystemAudioCheck: UIStyle.SwitchRow!
    var recMicCheck: UIStyle.SwitchRow!
    var recCameraCheck: UIStyle.SwitchRow!
    var recCameraCircleCheck: UIStyle.SwitchRow!
    var recCameraMirrorCheck: UIStyle.SwitchRow!
    var recCameraWidthSlider: NSSlider!
    var recCameraWidthLabel: NSTextField!

    // 人脸看守
    var presenceCheck: UIStyle.SwitchRow!
    var presenceStatusHint: NSTextField!
    var presenceLockStepper: NSStepper!
    var presenceLockValueLabel: NSTextField!
    var presenceConfirmStepper: NSStepper!
    var presenceConfirmValueLabel: NSTextField!
    var presenceGraceStepper: NSStepper!
    var presenceGraceValueLabel: NSTextField!
    var presenceSaveCheck: UIStyle.SwitchRow!
    var presenceStrangerCheck: UIStyle.SwitchRow!
    var presenceEnrollButton: NSButton!
    var presenceOwnerStatusLabel: NSTextField!

    /// 正在编辑的配置(每次打开窗口时从磁盘重读)
    var config = AppConfig.load()

    // 编辑面板(sheet)的控件与状态
    var sheet: NSWindow?
    var sheetNameField: NSTextField!
    var sheetFileField: NSTextField!
    var sheetTextView: NSTextView!
    var editingIndex = -1

    func show() {
        settingsDebugLog("打开设置窗口")
        if window == nil { buildWindow() }
        config = AppConfig.load()
        reloadMenuChecks()
        reloadTemplates()
        reloadScreenshotControls()
        reloadRecordingControls()
        reloadPresenceControls()
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow else { return }
        UserDefaults.standard.set(NSStringFromRect(window.frame), forKey: "settingsWindowFrame")
        // 关窗时若正在注册主人脸,取消并恢复看守,避免摄像头常开、控件锁死
        Task { @MainActor in PresenceMonitor.shared.cancelEnroll() }
    }

    // MARK: - 界面构建

    var sidebarRows: [UIStyle.SidebarRow] = []
    var sidebarPages: [NSView] = []
    var tabView: NSTabView!

    /// 分类定义（顺序与下方 buildXxxTab 调用一一对应，各配专属主题色）
    private static let categories: [(zh: String, en: String, symbol: String, tint: () -> NSColor)] = [
        ("菜单", "Menu", "list.bullet.indent", { UIStyle.Palette.Category.menu }),
        ("鼠标", "Mouse", "computermouse.fill", { UIStyle.Palette.Category.mouse }),
        ("模板", "Templates", "doc.badge.plus", { UIStyle.Palette.Category.template }),
        ("截图", "Screenshot", "camera.viewfinder", { UIStyle.Palette.Category.screenshot }),
        ("录屏", "Recording", "record.circle", { UIStyle.Palette.Category.recording }),
        ("人脸", "Presence", "person.crop.circle.badge.checkmark", { UIStyle.Palette.Category.presence }),
        ("关于", "About", "sparkles", { UIStyle.Palette.Category.about }),
    ]

    @objc private func sidebarRowClicked(_ sender: UIStyle.SidebarRow) {
        guard let index = sidebarRows.firstIndex(of: sender) else { return }
        selectCategory(index)
    }

    /// 切换分类并记住选择（下次打开直接定位到上次的分类）
    func selectCategory(_ index: Int) {
        guard sidebarRows.indices.contains(index) else { return }
        for (i, row) in sidebarRows.enumerated() {
            row.isSelected = (i == index)
            if i < sidebarPages.count { sidebarPages[i].isHidden = (i != index) }
        }
        UserDefaults.standard.set(index, forKey: "settingsSelectedTab")
    }

    private func buildWindow() {
        window = SettingsWindow(
            contentRect: NSRect(x: 0, y: 0, width: UIStyle.Metrics.windowWidth, height: UIStyle.Metrics.windowHeight),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.keyHandler = self
        window.title = "FlowBox"
        UIStyle.applyWindowChrome(window, subtitle: L10n.tr("设置", "Settings"))
        window.minSize = NSSize(width: UIStyle.Metrics.minimumWindowWidth, height: UIStyle.Metrics.minimumWindowHeight)
        window.delegate = self
        if let savedFrame = UserDefaults.standard.string(forKey: "settingsWindowFrame") {
            // 旧版窗口比现在窄，恢复位置时先夹到最小尺寸
            var frame = NSRectFromString(savedFrame)
            frame.size.width = max(frame.size.width, window.minSize.width)
            frame.size.height = max(frame.size.height, window.minSize.height)
            window.setFrame(frame, display: false)
        } else {
            window.center()
        }

        guard let content = window.contentView else { return }
        // 内容列不铺满窗材质,纯 windowBackground 跟手最稳;
        // NSBox 动态色与外观热切换的兼容由 attachAppearanceKick 兜底(全树 needsDisplay)
        UIStyle.attachAppearanceKick(to: content)

        // 侧栏材质必须用 withinWindow 混合:behindWindow 实测会把整个窗口钉死在
        // 切换前的外观(系统深→浅热切换后窗口全亮、浅→深全白),withinWindow 双向跟手
        let sidebarMaterial = NSVisualEffectView()
        sidebarMaterial.material = .sidebar
        sidebarMaterial.blendingMode = .withinWindow
        sidebarMaterial.state = .active
        sidebarMaterial.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(sidebarMaterial)
        
        let divider = UIStyle.LayerBackedView()
        divider.fill = UIStyle.Palette.hairline
        divider.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(divider)

        // ===== 侧栏：品牌标识 + 分类导航行（锚顶部）+ 版本号（锚底部）=====
        // 行区与版本号之间不设贯穿视图：侧栏整体上下钉死时，
        // makeKey 布局会把窗口高度压到侧栏内容高度（实测 312pt 的布局循环）
        let brandRow = UIStyle.hStack(spacing: UIStyle.Metrics.sp10)
        let brandIcon = NSImageView()
        brandIcon.image = NSApp.applicationIconImage
        brandIcon.imageScaling = .scaleProportionallyUpOrDown
        brandIcon.translatesAutoresizingMaskIntoConstraints = false
        brandIcon.widthAnchor.constraint(equalToConstant: 32).isActive = true
        brandIcon.heightAnchor.constraint(equalToConstant: 32).isActive = true
        brandRow.addArrangedSubview(brandIcon)

        let brandText = UIStyle.vStack(spacing: 1)
        brandText.addArrangedSubview(UIStyle.label("FlowBox", font: UIStyle.Text.display(.bold), color: UIStyle.Palette.text))
        brandText.addArrangedSubview(UIStyle.label(
            L10n.tr("极简工具箱", "Minimal Toolbox"),
            font: UIStyle.Text.micro(), color: UIStyle.Palette.textTertiary
        ))
        brandRow.addArrangedSubview(brandText)
        content.addSubview(brandRow)

        let brandDivider = UIStyle.hairline()
        brandDivider.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(brandDivider)

        let sidebar = UIStyle.vStack(spacing: UIStyle.Metrics.sp4)
        sidebar.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(sidebar)
        for category in Self.categories {
            let row = UIStyle.SidebarRow(
                symbol: category.symbol,
                title: L10n.tr(category.zh, category.en),
                tint: category.tint(),
                target: self,
                action: #selector(sidebarRowClicked(_:))
            )
            sidebarRows.append(row)
            sidebar.addArrangedSubview(row)
            UIStyle.fillWidth(row, in: sidebar)
        }
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
        let versionRow = UIStyle.hStack(spacing: UIStyle.Metrics.sp6)
        versionRow.addArrangedSubview(UIStyle.pill("v" + version, font: UIStyle.Text.mono(10, weight: .medium), color: UIStyle.Palette.textSecondary))
        versionRow.addArrangedSubview(UIStyle.spacer())
        versionRow.addArrangedSubview(UIStyle.label("⌘1–7", font: UIStyle.Text.mono(10), color: UIStyle.Palette.textTertiary))
        versionRow.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(versionRow)

        // ===== 内容列：页面滚动区 + 底部状态行 =====
        let column = NSView()
        column.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(column)

        // 页面宿主：自管理的弹性容器。不把 NSTabView 放进视图树——
        // 带多页内容的 NSTabView 高度不可拉伸，上下钉死的等式链会让
        // AppKit 在 makeKey 时把窗口整个压到内容 fitting 最小尺寸。
        // tabView 仅作脚手架数据源，真正的页面挂在 pageHost 上切换。
        let pageHost = NSView()
        pageHost.translatesAutoresizingMaskIntoConstraints = false
        column.addSubview(pageHost)

        tabView = NSTabView()
        tabView.tabViewType = .noTabsNoBorder
        tabView.tabViewBorderType = .none

        buildMenuTab(tabView: tabView)
        buildMouseTab(tabView: tabView)
        buildTemplateTab(tabView: tabView)
        buildScreenshotTab(tabView: tabView)
        buildRecordingTab(tabView: tabView)
        buildPresenceTab(tabView: tabView)
        buildAboutTab(tabView: tabView)

        var pages: [NSView] = []
        for item in tabView.tabViewItems {
            guard let page = item.view else { continue }
            page.translatesAutoresizingMaskIntoConstraints = false
            pageHost.addSubview(page)
            NSLayoutConstraint.activate([
                page.leadingAnchor.constraint(equalTo: pageHost.leadingAnchor),
                page.trailingAnchor.constraint(equalTo: pageHost.trailingAnchor),
                page.topAnchor.constraint(equalTo: pageHost.topAnchor),
                page.bottomAnchor.constraint(equalTo: pageHost.bottomAnchor),
            ])
            page.isHidden = true
            pages.append(page)
        }
        sidebarPages = pages

        let footerSep = separatorView()
        footerSep.translatesAutoresizingMaskIntoConstraints = false
        column.addSubview(footerSep)

        let footer = UIStyle.hStack(spacing: UIStyle.Metrics.sp6)
        footer.translatesAutoresizingMaskIntoConstraints = false
        footer.addArrangedSubview(UIStyle.statusDot(UIStyle.Palette.success.withAlphaComponent(0.9)))
        footer.addArrangedSubview(UIStyle.label(
            L10n.tr("改动即时生效 · 自动同步到配置文件", "Changes apply instantly · Auto-synced to config file"),
            font: UIStyle.Text.micro(), color: UIStyle.Palette.textSecondary))
        footer.addArrangedSubview(UIStyle.spacer())
        footer.addArrangedSubview(UIStyle.label(
            L10n.tr("⌘1–7 切换分类 · ⌘, 快速打开", "⌘1–7 switch category · ⌘, quick open"),
            font: UIStyle.Text.footnote(), color: UIStyle.Palette.textTertiary))
        column.addSubview(footer)

        NSLayoutConstraint.activate([
            sidebarMaterial.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            sidebarMaterial.widthAnchor.constraint(equalToConstant: UIStyle.Metrics.sidebarWidth),
            sidebarMaterial.topAnchor.constraint(equalTo: content.topAnchor),
            sidebarMaterial.bottomAnchor.constraint(equalTo: content.bottomAnchor),

            // 竖分隔线：只定宽。不能复用 hairline()——它带 heightAnchor==1（水平线设计），
            // 竖着再上下钉死会把窗口内容高度也钉成 1pt，触发 AppKit 强制改窗口尺寸
            divider.leadingAnchor.constraint(equalTo: sidebarMaterial.trailingAnchor),
            divider.widthAnchor.constraint(equalToConstant: 1),
            divider.topAnchor.constraint(equalTo: content.topAnchor),
            divider.bottomAnchor.constraint(equalTo: content.bottomAnchor),

            // 侧栏品牌与行区从红绿灯安全距离下开始（只锚顶，版本号只锚底，中间不贯穿）
            brandRow.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: UIStyle.Metrics.sp14),
            brandRow.trailingAnchor.constraint(lessThanOrEqualTo: sidebarMaterial.trailingAnchor, constant: -UIStyle.Metrics.sp12),
            brandRow.topAnchor.constraint(equalTo: content.topAnchor, constant: UIStyle.Metrics.titlebarClearance + UIStyle.Metrics.sp2),

            brandDivider.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: UIStyle.Metrics.sp14),
            brandDivider.trailingAnchor.constraint(equalTo: sidebarMaterial.trailingAnchor, constant: -UIStyle.Metrics.sp14),
            brandDivider.topAnchor.constraint(equalTo: brandRow.bottomAnchor, constant: UIStyle.Metrics.sp12),

            sidebar.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: UIStyle.Metrics.sp10),
            sidebar.trailingAnchor.constraint(equalTo: sidebarMaterial.trailingAnchor, constant: -UIStyle.Metrics.sp10),
            sidebar.topAnchor.constraint(equalTo: brandDivider.bottomAnchor, constant: UIStyle.Metrics.sp12),

            versionRow.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: UIStyle.Metrics.sp14),
            versionRow.trailingAnchor.constraint(equalTo: sidebarMaterial.trailingAnchor, constant: -UIStyle.Metrics.sp14),
            versionRow.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -UIStyle.Metrics.sp14),

            column.leadingAnchor.constraint(equalTo: divider.trailingAnchor),
            column.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            column.topAnchor.constraint(equalTo: content.topAnchor),
            column.bottomAnchor.constraint(equalTo: content.bottomAnchor),

            pageHost.leadingAnchor.constraint(equalTo: column.leadingAnchor),
            pageHost.trailingAnchor.constraint(equalTo: column.trailingAnchor),
            pageHost.topAnchor.constraint(equalTo: column.topAnchor),

            footerSep.leadingAnchor.constraint(equalTo: column.leadingAnchor, constant: UIStyle.Metrics.sp20),
            footerSep.trailingAnchor.constraint(equalTo: column.trailingAnchor, constant: -UIStyle.Metrics.sp20),
            footerSep.heightAnchor.constraint(equalToConstant: 1),
            footerSep.topAnchor.constraint(equalTo: pageHost.bottomAnchor, constant: UIStyle.Metrics.sp10),

            footer.leadingAnchor.constraint(equalTo: column.leadingAnchor, constant: UIStyle.Metrics.sp20),
            footer.trailingAnchor.constraint(equalTo: column.trailingAnchor, constant: -UIStyle.Metrics.sp20),
            footer.topAnchor.constraint(equalTo: footerSep.bottomAnchor, constant: UIStyle.Metrics.sp8),
            footer.bottomAnchor.constraint(equalTo: column.bottomAnchor, constant: -UIStyle.Metrics.sp12),
        ])

        sidebar.setAccessibilityLabel(L10n.tr("设置分类导航", "Settings category navigation"))
        sidebar.setAccessibilityHelp(L10n.tr("选择菜单、鼠标、模板、截图、录屏、人脸或关于分类。", "Choose Menu, Mouse, Templates, Screenshot, Recording, Presence, or About."))

        applySettingsAccessibility(in: content)

        // 恢复上次停留的分类
        let saved = UserDefaults.standard.integer(forKey: "settingsSelectedTab")
        selectCategory(sidebarRows.indices.contains(saved) ? saved : 0)
    }

    /// Reusable permission status card used by feature tabs.
    /// 已授权时收敛成紧凑单行状态条，减少视觉占位；未授权时展开说明并突出引导。
    func permissionStatusCard(
        name: String,
        purpose: String,
        granted: Bool,
        settingsKey: String
    ) -> NSBox {
        let inner = UIStyle.vStack(spacing: UIStyle.Metrics.sp8)

        let topRow = UIStyle.hStack(spacing: UIStyle.Metrics.sp10)
        let status = granted ? L10n.tr("已授权", "Granted") : L10n.tr("需要授权", "Required")
        let titleLabel = UIStyle.label(
            shortName(name),
            font: UIStyle.Text.body(.semibold),
            color: UIStyle.Palette.text
        )
        topRow.addArrangedSubview(titleLabel)

        let pill = UIStyle.statusPill(
            status,
            color: granted ? UIStyle.Palette.success : UIStyle.Palette.warning,
            background: granted ? UIStyle.Palette.successSoft : UIStyle.Palette.warningSoft
        )
        pill.setAccessibilityElement(true)
        pill.setAccessibilityLabel(L10n.tr("权限状态", "Permission status"))
        pill.setAccessibilityValue(status)
        topRow.addArrangedSubview(pill)
        topRow.addArrangedSubview(UIStyle.spacer())

        let btnTitle = granted
            ? L10n.tr("系统设置", "System Settings")
            : L10n.tr("前往授权", "Grant Access")
        let button = granted
            ? UIStyle.secondaryButton(btnTitle, target: self, action: #selector(openPermissionSettings(_:)))
            : UIStyle.primaryButton(btnTitle, target: self, action: #selector(openPermissionSettings(_:)))
        button.identifier = NSUserInterfaceItemIdentifier(settingsKey)
        button.setAccessibilityLabel(L10n.tr("打开系统设置中的" + name, "Open " + name + " in System Settings"))
        button.setAccessibilityHelp(purpose)
        topRow.addArrangedSubview(button)
        inner.addArrangedSubview(topRow)
        UIStyle.fillWidth(topRow, in: inner)

        if !granted {
            let hint = UIStyle.hint(purpose)
            inner.addArrangedSubview(hint)
            UIStyle.fillWidth(hint, in: inner)
        }
        return UIStyle.card(
            inner,
            padding: granted ? UIStyle.Metrics.sp12 : UIStyle.Metrics.cardPadding,
            tintFill: granted ? UIStyle.Palette.success.withAlphaComponent(0.06) : UIStyle.Palette.warning.withAlphaComponent(0.08),
            tintBorder: granted ? UIStyle.Palette.success.withAlphaComponent(0.24) : UIStyle.Palette.warning.withAlphaComponent(0.32)
        )
    }

    /// 权限名在卡片标题里带了中英对照（如「屏幕录制 / Screen Recording」），按钮上只用中文短名
    private func shortName(_ name: String) -> String {
        let head = name.components(separatedBy: "/").first ?? name
        return head.trimmingCharacters(in: .whitespaces)
    }

    @objc func openPermissionSettings(_ sender: NSButton) {
        switch sender.identifier?.rawValue {
        case "accessibility": PermissionManager.openAccessibilitySettings()
        case "screenCapture": PermissionManager.openScreenCaptureSettings()
        case "camera":
            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera") { NSWorkspace.shared.open(url) }
        case "microphone":
            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone") { NSWorkspace.shared.open(url) }
        default: break
        }
    }

    /// 录屏相关的多项权限：一行一个权限（名称 + 状态 + 对应设置入口），行间细线分组。
    func permissionSummaryCard(_ items: [(name: String, granted: Bool, settingsKey: String)]) -> NSBox {
        let inner = UIStyle.vStack(spacing: UIStyle.Metrics.sp8)

        inner.addArrangedSubview(UIStyle.label(
            L10n.tr("所需权限", "Required Permissions"),
            font: UIStyle.Text.caption(.semibold), color: UIStyle.Palette.textSecondary))

        for (idx, item) in items.enumerated() {
            let row = UIStyle.hStack(spacing: UIStyle.Metrics.sp10)

            let nameLabel = UIStyle.label(item.name, font: UIStyle.Text.body(.medium), color: UIStyle.Palette.text)
            row.addArrangedSubview(nameLabel)

            let status = item.granted ? L10n.tr("已授权", "Granted") : L10n.tr("需要授权", "Required")
            let pill = UIStyle.statusPill(
                status,
                color: item.granted ? UIStyle.Palette.success : UIStyle.Palette.warning,
                background: item.granted ? UIStyle.Palette.successSoft : UIStyle.Palette.warningSoft)
            pill.setAccessibilityElement(true)
            pill.setAccessibilityLabel(item.name)
            pill.setAccessibilityValue(status)
            row.addArrangedSubview(pill)

            row.addArrangedSubview(UIStyle.spacer())

            let button = UIStyle.secondaryButton(L10n.tr("设置", "Settings"), target: self, action: #selector(openPermissionSettings(_:)))
            button.identifier = NSUserInterfaceItemIdentifier(item.settingsKey)
            button.setAccessibilityLabel(L10n.tr("打开" + item.name + "系统设置", "Open " + item.name + " settings"))
            button.setAccessibilityHelp(L10n.tr("在系统设置中管理此权限。", "Manage this permission in System Settings."))
            row.addArrangedSubview(button)

            inner.addArrangedSubview(row)
            UIStyle.fillWidth(row, in: inner)

            if idx < items.count - 1 {
                let sep = UIStyle.hairline()
                inner.addArrangedSubview(sep)
                UIStyle.fillWidth(sep, in: inner)
            }
        }
        return UIStyle.card(inner, padding: UIStyle.Metrics.sp14)
    }

    func cardBox(containing inner: NSView) -> NSBox {
        UIStyle.card(inner)
    }

    /// Adds descriptive labels/help/value text without changing control behavior.
    func applySettingsAccessibility(in root: NSView) {
        stepSlider?.setAccessibilityLabel(L10n.tr("最短滚动步长", "Minimum scroll step"))
        stepSlider?.setAccessibilityHelp(L10n.tr("调整每次滚动的最短距离。", "Adjust the minimum distance per scroll."))
        stepSlider?.setAccessibilityValue(String(format: "%.0f", stepSlider?.doubleValue ?? 0))
        penSlider?.setAccessibilityLabel(L10n.tr("画笔宽度", "Pen width"))
        penSlider?.setAccessibilityValue(String(format: "%.0f px", penSlider?.doubleValue ?? 0))
        mosaicSlider?.setAccessibilityLabel(L10n.tr("马赛克粒度", "Mosaic size"))
        mosaicSlider?.setAccessibilityValue(String(format: "%.0f px", mosaicSlider?.doubleValue ?? 0))
        recCameraWidthSlider?.setAccessibilityLabel(L10n.tr("画中画宽度", "Picture-in-picture width"))
        recCameraWidthSlider?.setAccessibilityValue(String(format: "%.0f px", recCameraWidthSlider?.doubleValue ?? 0))
        penWell?.setAccessibilityLabel(L10n.tr("画笔颜色", "Pen color"))
        shotRecorder?.setAccessibilityLabel(L10n.tr("截图快捷键录制器", "Screenshot hotkey recorder"))
        shotRecorder?.setAccessibilityHelp(L10n.tr("点击后按下新的组合键，按 Esc 取消。", "Click, then press a new shortcut; press Escape to cancel."))
        recRecorder?.setAccessibilityLabel(L10n.tr("录屏快捷键录制器", "Recording hotkey recorder"))
        recRecorder?.setAccessibilityHelp(L10n.tr("点击后按下新的组合键，按 Esc 取消。", "Click, then press a new shortcut; press Escape to cancel."))
    }

    func separatorView() -> NSView {
        UIStyle.hairline()
    }

    func sectionHeader(_ title: String, subtitle: String, symbol: String? = nil, tint: NSColor = UIStyle.Palette.accent) -> NSView {
        UIStyle.sectionHeader(title: title, subtitle: subtitle, symbol: symbol, tint: tint)
    }

    /// 根据文件扩展名挑选 SF Symbol，让模板列表一目了然
    private func templateSymbol(for filename: String) -> String {
        let ext = (filename as NSString).pathExtension.lowercased()
        switch ext {
        case "md", "markdown", "txt": return "doc.text"
        case "docx", "doc", "rtf": return "doc.richtext"
        case "xlsx", "xls", "csv": return "tablecells"
        case "pptx", "ppt": return "rectangle.on.rectangle"
        case "json", "yaml", "yml", "xml", "plist": return "curlybraces"
        case "swift", "py", "js", "ts", "sh", "html", "css": return "chevron.left.forwardslash.chevron.right"
        default: return "doc"
        }
    }

    /// 一行模板:[✓ 图标 名称] [文件名] …… [↑] [↓] [编辑] [删除]
    /// 操作按钮靠右对齐，行与行之间按钮位置固定，不会随文件名长度左右游移
    func makeTemplateRow(index: Int, item: NewFileItem) -> NSView {
        let row = UIStyle.hStack(spacing: UIStyle.Metrics.sp8)
        row.edgeInsets = NSEdgeInsets(top: UIStyle.Metrics.sp4, left: UIStyle.Metrics.sp6, bottom: UIStyle.Metrics.sp4, right: UIStyle.Metrics.sp6)

        let check = UIStyle.checkbox("", target: self, action: #selector(toggleTemplate(_:)))
        check.tag = index
        check.state = item.enabled ? .on : .off
        check.setAccessibilityLabel(item.displayName)
        row.addArrangedSubview(check)

        row.addArrangedSubview(UIStyle.iconChip(
            symbol: templateSymbol(for: item.displayFilename),
            size: 24,
            tint: UIStyle.Palette.Category.template,
            pointSize: 11,
            solid: false
        ))

        let nameLabel = UIStyle.label(item.displayName, font: UIStyle.Text.body(.medium), color: UIStyle.Palette.text)
        row.addArrangedSubview(nameLabel)

        row.addArrangedSubview(UIStyle.pill(item.displayFilename))
        row.addArrangedSubview(UIStyle.spacer())

        let up = smallButton(symbol: "chevron.up", action: #selector(moveTemplateUp(_:)), tag: index)
        let upLabel = L10n.tr("上移模板", "Move template up")
        up.setAccessibilityLabel(upLabel)
        up.toolTip = upLabel
        up.isEnabled = index > 0
        row.addArrangedSubview(up)

        let down = smallButton(symbol: "chevron.down", action: #selector(moveTemplateDown(_:)), tag: index)
        let downLabel = L10n.tr("下移模板", "Move template down")
        down.setAccessibilityLabel(downLabel)
        down.toolTip = downLabel
        down.isEnabled = index < config.newFiles.count - 1
        row.addArrangedSubview(down)

        let edit = smallButton(symbol: "square.and.pencil", action: #selector(editTemplate(_:)), tag: index)
        let editLabel = L10n.tr("编辑模板", "Edit template")
        edit.setAccessibilityLabel(editLabel)
        edit.toolTip = editLabel
        row.addArrangedSubview(edit)

        let remove = smallButton(symbol: "trash", action: #selector(removeTemplate(_:)), tag: index)
        if let btn = remove as? UIStyle.LayerBackedButton {
            btn.hoverFillColor = UIStyle.Palette.dangerSoft
            btn.contentTintColor = UIStyle.Palette.danger.withAlphaComponent(0.8)
        }
        let removeLabel = L10n.tr("删除模板", "Delete template")
        remove.setAccessibilityLabel(removeLabel)
        remove.toolTip = removeLabel
        row.addArrangedSubview(remove)

        return row
    }

    func smallButton(symbol: String, action: Selector, tag: Int) -> NSButton {
        let button = UIStyle.iconButton(symbol: symbol, target: self, action: action)
        button.tag = tag
        return button
    }

    // MARK: - 刷新

    func reloadMenuChecks() {
        let mirror = Mirror(reflecting: config.menu)
        for child in mirror.children {
            if let key = child.label, let check = menuChecks[key], let on = child.value as? Bool {
                check.state = on ? .on : .off
            }
        }
        // 有权限时按 isRunning,无权限时按配置值(避免每次打开都显示为关)
        let trust = PermissionManager.isAccessibilityTrusted && PermissionManager.canCreateEventTap()
        if trust {
            reverseCheck.state = ScrollReverser.shared.isRunning ? .on : .off
        } else {
            reverseCheck.state = config.scroll.reverseMouseWheel ? .on : .off
        }
        smoothCheck.state = config.scroll.smoothScrolling ? .on : .off
        hiderCheck.state = config.menuBar.hiderEnabled ? .on : .off
        updateSmoothControlsEnabled()
    }

    /// 流畅滚动关着时,步长控件置灰
    func updateSmoothControlsEnabled() {
        let on = smoothCheck.state == .on
        stepSlider.isEnabled = on
        stepField.isEnabled = on
        stepStepper?.isEnabled = on
    }

    func reloadTemplates() {
        listStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        for (index, item) in config.newFiles.enumerated() {
            let row = makeTemplateRow(index: index, item: item)
            row.translatesAutoresizingMaskIntoConstraints = false
            listStack.addArrangedSubview(row)
            UIStyle.fillWidth(row, in: listStack, inset: UIStyle.Metrics.sp16)
            row.heightAnchor.constraint(greaterThanOrEqualToConstant: 28).isActive = true
            if index < config.newFiles.count - 1 {
                let sep = UIStyle.hairline()
                listStack.addArrangedSubview(sep)
                UIStyle.fillWidth(sep, in: listStack, inset: UIStyle.Metrics.sp16)
            }
        }
        if config.newFiles.isEmpty {
            listStack.addArrangedSubview(UIStyle.label(
                L10n.tr("暂无模板，点击「添加模板」新建", "No templates — click Add Template to create"),
                font: UIStyle.Text.body(), color: UIStyle.Palette.textSecondary))
        }
    }

    func save() {
        config.write()
    }

    // MARK: - 动作

    @objc func toggleMenu(_ sender: UIStyle.SwitchRow) {
        settingsDebugLog("toggleMenu key=\(sender.identifier?.rawValue ?? "?") state=\(sender.state.rawValue)")
        guard let key = sender.identifier?.rawValue else { return }
        let on = sender.state == .on
        switch key {
        case "copyFolder": config.menu.copyFolder = on
        case "copySelection": config.menu.copySelection = on
        case "openTerminal": config.menu.openTerminal = on
        case "goUp": config.menu.goUp = on
        case "newFile": config.menu.newFile = on
        default: return
        }
        save()
    }

    /// 模板行仍是勾选框（列表里一行一个项，用开关会显得笨重），所以这里保持 NSButton
    @objc func toggleTemplate(_ sender: NSButton) {
        settingsDebugLog("toggleTemplate index=\(sender.tag) state=\(sender.state.rawValue)")
        let index = sender.tag
        guard config.newFiles.indices.contains(index) else { return }
        config.newFiles[index].enabled = sender.state == .on
        save()
    }

    @objc func removeTemplate(_ sender: NSButton) {
        guard config.newFiles.indices.contains(sender.tag) else { return }
        config.newFiles.remove(at: sender.tag)
        save()
        reloadTemplates()
    }

    @objc func addTemplate() {
        config.newFiles.append(
            NewFileItem(name: L10n.tr("新模板", "New Template"), filename: L10n.tr("新建文件.txt", "New File.txt"), content: "", enabled: true)
        )
        save()
        reloadTemplates()
        openEditSheet(index: config.newFiles.count - 1)
    }

    @objc func resetTemplates() {
        // Restore only template data; preserve all other user settings.
        config.newFiles = AppConfig.defaultConfig().newFiles
        save()
        reloadTemplates()
    }

    @objc func toggleReverse(_ sender: UIStyle.SwitchRow) {
        settingsDebugLog("toggleReverse state=\(sender.state.rawValue)")
        if sender.state == .off {
            config.scroll.reverseMouseWheel = false
            save()
            applyScrollEngine()
            return
        }
        // 已有效授权 → 直接开,不弹窗
        if PermissionManager.isEffectivelyTrusted {
            config.scroll.reverseMouseWheel = true
            save()
            applyScrollEngine()
            if ScrollReverser.shared.isRunning { return }
            // 极少:检测 pass 但仍起不来 → 输入监控提示(单次)
            sender.state = .off
            config.scroll.reverseMouseWheel = false
            save()
            applyScrollEngine()
            guard shouldShowPermissionAlert(key: "accessibility_input") else { return }
            let alert = NSAlert()
            alert.messageText = L10n.tr("权限不足(输入监控)", "Permission Required (Input Monitoring)")
            alert.informativeText = L10n.tr("辅助功能已开,但创建事件拦截仍失败。请到 系统设置 → 隐私与安全性 → 输入监控 中也允许 FlowBox,然后重启。", "Accessibility granted but event tap still fails. Please also allow FlowBox in System Settings → Privacy & Security → Input Monitoring, then restart.")
            alert.addButton(withTitle: L10n.tr("打开系统设置", "Open System Settings"))
            alert.addButton(withTitle: L10n.tr("取消", "Cancel"))
            if alert.runModal() == .alertFirstButtonReturn {
                PermissionManager.openInputMonitoringSettings()
            }
            return
        }
        // 未授权:先弹系统授权框(最多弹这一次)
        let prompted = PermissionManager.requestAccessibilityPrompt()
        // 给系统 0.8s 写入 TCC,轮询一次
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self, weak sender] in
            guard let self = self, let sender = sender else { return }
            // 后台轮询最多 3 秒等 tccd 落盘
            DispatchQueue.global(qos: .userInitiated).async {
                let ok = PermissionManager.waitForTrust(timeout: 3.0)
                DispatchQueue.main.async {
                    if ok {
                        self.config.scroll.reverseMouseWheel = true
                        self.save()
                        self.applyScrollEngine()
                        if ScrollReverser.shared.isRunning {
                            sender.state = .on
                            self.reloadMenuChecks()
                            return
                        }
                    }
                    // 仍失败 → 单次引导弹窗(用户取消授权或未重启)
                    sender.state = .off
                    self.config.scroll.reverseMouseWheel = false
                    self.save()
                    self.applyScrollEngine()
                    self.reloadMenuChecks()
                    guard self.shouldShowPermissionAlert(key: "accessibility") else { return }
                    let alert = NSAlert()
                    alert.messageText = L10n.tr("需要「辅助功能」权限", "Accessibility Permission Required")
                    alert.informativeText = """
                    请到 系统设置 → 隐私与安全性 → 辅助功能 中允许「FlowBox」
                    (若刚点过允许,请把开关关掉再打开,必要时重启 FlowBox),
                    然后回来重新打开此开关;若仍无效,到 输入监控 里同样操作一次。
                    """
                    alert.addButton(withTitle: L10n.tr("打开系统设置", "Open System Settings"))
                    alert.addButton(withTitle: L10n.tr("取消", "Cancel"))
                    if alert.runModal() == .alertFirstButtonReturn {
                        PermissionManager.openAccessibilitySettings()
                    }
                }
            }
        }
        // 乐观:先按开启保存,等回调再校正,避免 UI 闪烁
        config.scroll.reverseMouseWheel = true
        save()
        applyScrollEngine()
        _ = prompted
    }

    private var lastPermissionAlert: [String: Date] = [:]
    func shouldShowPermissionAlert(key: String) -> Bool {
        if let last = lastPermissionAlert[key], Date().timeIntervalSince(last) < 5 { return false }
        lastPermissionAlert[key] = Date()
        return true
    }

    @objc func moveTemplateUp(_ sender: NSButton) {
        let index = sender.tag
        guard index > 0, config.newFiles.indices.contains(index) else { return }
        config.newFiles.swapAt(index, index - 1)
        save()
        reloadTemplates()
    }

    @objc func moveTemplateDown(_ sender: NSButton) {
        let index = sender.tag
        guard config.newFiles.indices.contains(index), index < config.newFiles.count - 1 else { return }
        config.newFiles.swapAt(index, index + 1)
        save()
        reloadTemplates()
    }

    // MARK: - 平滑滚动

    /// 按最新配置决定引擎启停,并同步运行参数(反转或平滑任一开启都需要引擎)
    func applyScrollEngine() {
        let running = ScrollReverser.shared.isRunning
        let needed = config.scroll.reverseMouseWheel || config.scroll.smoothScrolling
        if needed && !running { _ = ScrollReverser.shared.start() }
        if !needed && running { ScrollReverser.shared.stop() }
        ScrollReverser.shared.reverseEnabled = config.scroll.reverseMouseWheel
        ScrollReverser.shared.smoothEnabled = config.scroll.smoothScrolling
        ScrollReverser.shared.minStep = config.scroll.minStep
        reverseCheck.state = ScrollReverser.shared.isRunning && config.scroll.reverseMouseWheel ? .on : .off
    }

    @objc func toggleSmooth(_ sender: UIStyle.SwitchRow) {
        settingsDebugLog("toggleSmooth state=\(sender.state.rawValue)")
        let on = sender.state == .on
        if on, !PermissionManager.isEffectivelyTrusted {
            // 与反转同一套授权流程,避免重复弹
            _ = PermissionManager.requestAccessibilityPrompt()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                DispatchQueue.global(qos: .userInitiated).async {
                    let ok = PermissionManager.waitForTrust(timeout: 3.0)
                    DispatchQueue.main.async { [weak self] in
                        guard let self = self else { return }
                        if ok {
                            self.config.scroll.smoothScrolling = true
                            self.save()
                            self.applyScrollEngine()
                            self.updateSmoothControlsEnabled()
                            self.reloadMenuChecks()
                            return
                        }
                        sender.state = .off
                        self.config.scroll.smoothScrolling = false
                        self.save()
                        self.applyScrollEngine()
                        self.updateSmoothControlsEnabled()
                    }
                }
            }
            config.scroll.smoothScrolling = true
            save()
            applyScrollEngine()
            updateSmoothControlsEnabled()
            return
        }
        config.scroll.smoothScrolling = on
        updateSmoothControlsEnabled()
        save()
        applyScrollEngine()
    }

    // MARK: - 菜单栏收纳

    @objc func toggleHider(_ sender: UIStyle.SwitchRow) {
        let on = sender.state == .on
        settingsDebugLog("toggleHider state=\(sender.state.rawValue)")
        config.menuBar.hiderEnabled = on
        save()
        MenuBarHider.shared.setEnabled(on)
    }



    @objc func stepSliderChanged(_ sender: NSSlider) {
        stepField.stringValue = String(format: "%.0f", sender.doubleValue)
        syncStepConfig(sender.doubleValue)
    }

    @objc func stepFieldChanged() {
        let clamped = min(max(stepField.doubleValue, 5), 300)
        if abs(clamped - stepField.doubleValue) > 0.001 {
            stepField.stringValue = String(format: "%.0f", clamped)
        }
        stepSlider.doubleValue = clamped
        syncStepConfig(clamped)
    }

    @objc func stepStepperChanged(_ sender: NSStepper) {
        stepSlider.doubleValue = sender.doubleValue
        stepField.stringValue = String(format: "%.0f", sender.doubleValue)
        syncStepConfig(sender.doubleValue)
    }

    func syncStepConfig(_ value: Double) {
        settingsDebugLog("minStep=\(value)")
        config.scroll.minStep = value
        save()
        ScrollReverser.shared.minStep = value
    }

    @objc func editTemplate(_ sender: NSButton) {
        openEditSheet(index: sender.tag)
    }

    func openEditSheet(index: Int) {
        guard config.newFiles.indices.contains(index) else { return }
        editingIndex = index
        let item = config.newFiles[index]

        let sheetWindow = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 460, height: 400),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        sheetWindow.title = L10n.tr("编辑模板", "Edit Template")
        sheetWindow.backgroundColor = UIStyle.Palette.window

        let content = NSView(frame: sheetWindow.contentView!.bounds)
        content.autoresizingMask = [.width, .height]
        sheetWindow.contentView = content
        UIStyle.attachAppearanceKick(to: content)

        let stack = UIStyle.vStack(spacing: UIStyle.Metrics.sp10)
        content.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: UIStyle.Metrics.sp20),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -UIStyle.Metrics.sp20),
            stack.topAnchor.constraint(equalTo: content.topAnchor, constant: UIStyle.Metrics.sp18),
            stack.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -UIStyle.Metrics.sp16),
        ])

        let sheetHeader = UIStyle.sectionHeader(
            title: L10n.tr("编辑模板", "Edit Template"),
            subtitle: L10n.tr("设置右键「新建文件」的菜单名、文件名与初始内容", "Configure menu label, filename, and starter content"),
            symbol: "square.and.pencil"
        )
        stack.addArrangedSubview(sheetHeader)
        UIStyle.fillWidth(sheetHeader, in: stack)

        let nameLabel = UIStyle.label(L10n.tr("名称（菜单里显示）", "Name (shown in menu)"),
                                      font: UIStyle.Text.caption(.medium), color: UIStyle.Palette.textSecondary)
        sheetNameField = NSTextField()
        sheetNameField.stringValue = item.name
        sheetNameField.placeholderString = L10n.tr("如：Markdown 文档", "e.g. Markdown")
        sheetNameField.font = UIStyle.Text.body()
        stack.addArrangedSubview(nameLabel)
        stack.addArrangedSubview(sheetNameField)
        UIStyle.fillWidth(sheetNameField, in: stack)

        let fileLabel = UIStyle.label(L10n.tr("文件名（重名自动加序号）", "File name (auto-numbered on collision)"),
                                      font: UIStyle.Text.caption(.medium), color: UIStyle.Palette.textSecondary)
        sheetFileField = NSTextField()
        sheetFileField.stringValue = item.filename
        sheetFileField.placeholderString = L10n.tr("如：新建文档.md", "e.g. Document.md")
        sheetFileField.font = UIStyle.Text.mono(12)
        stack.addArrangedSubview(fileLabel)
        stack.addArrangedSubview(sheetFileField)
        UIStyle.fillWidth(sheetFileField, in: stack)

        let contentLabel = UIStyle.hint(
            item.isBase64
                ? L10n.tr("模板内容（二进制 Base64，一般无需修改）", "Template content (binary Base64, usually leave as-is)")
                : L10n.tr("模板内容（文件初始内容）", "Template content (initial file content)"),
            color: UIStyle.Palette.textSecondary,
            font: UIStyle.Text.caption(.medium)
        )
        stack.addArrangedSubview(contentLabel)
        UIStyle.fillWidth(contentLabel, in: stack)

        let textFrame = UIStyle.LayerBackedView()
        textFrame.fill = .textBackgroundColor
        textFrame.stroke = UIStyle.Palette.controlBorder
        textFrame.strokeWidth = 1
        textFrame.radius = UIStyle.Metrics.radiusM
        textFrame.translatesAutoresizingMaskIntoConstraints = false

        let textScroll = NSScrollView()
        textScroll.hasVerticalScroller = true
        textScroll.borderType = .noBorder
        textScroll.drawsBackground = false
        textScroll.translatesAutoresizingMaskIntoConstraints = false
        textFrame.addSubview(textScroll)
        NSLayoutConstraint.activate([
            textScroll.leadingAnchor.constraint(equalTo: textFrame.leadingAnchor, constant: 2),
            textScroll.trailingAnchor.constraint(equalTo: textFrame.trailingAnchor, constant: -2),
            textScroll.topAnchor.constraint(equalTo: textFrame.topAnchor, constant: 2),
            textScroll.bottomAnchor.constraint(equalTo: textFrame.bottomAnchor, constant: -2),
            textFrame.heightAnchor.constraint(greaterThanOrEqualToConstant: 130),
        ])
        let textView = NSTextView(frame: NSRect(x: 0, y: 0, width: 416, height: 130))
        textView.autoresizingMask = [.width]
        textView.isRichText = false
        textView.font = UIStyle.Text.mono(12)
        textView.textColor = UIStyle.Palette.text
        textView.textContainerInset = NSSize(width: UIStyle.Metrics.sp6, height: UIStyle.Metrics.sp6)
        textView.drawsBackground = false
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.string = item.content
        textScroll.documentView = textView
        sheetTextView = textView
        stack.addArrangedSubview(textFrame)
        UIStyle.fillWidth(textFrame, in: stack)

        let buttons = UIStyle.hStack(spacing: UIStyle.Metrics.sp8)
        buttons.addArrangedSubview(UIStyle.spacer())
        let cancel = UIStyle.secondaryButton(L10n.tr("取消", "Cancel"), target: self, action: #selector(sheetCancel))
        cancel.keyEquivalent = "\u{1b}"
        let ok = UIStyle.primaryButton(L10n.tr("保存", "Save"), target: self, action: #selector(sheetSave))
        ok.keyEquivalent = "\r"
        buttons.addArrangedSubview(cancel)
        buttons.addArrangedSubview(ok)
        stack.addArrangedSubview(buttons)
        UIStyle.fillWidth(buttons, in: stack)

        sheet = sheetWindow
        window.beginSheet(sheetWindow)
    }

    @objc func sheetCancel() {
        guard let sheetWindow = sheet else { return }
        window.endSheet(sheetWindow)
        sheet = nil
    }

    @objc func sheetSave() {
        guard let sheetWindow = sheet, config.newFiles.indices.contains(editingIndex) else { return }
        let name = sheetNameField.stringValue.trimmingCharacters(in: .whitespaces)
        let filename = sheetFileField.stringValue.trimmingCharacters(in: .whitespaces)
        if !name.isEmpty { config.newFiles[editingIndex].name = name }
        if !filename.isEmpty { config.newFiles[editingIndex].filename = filename }
        config.newFiles[editingIndex].content = sheetTextView.string
        save()
        window.endSheet(sheetWindow)
        sheet = nil
        reloadTemplates()
    }

    // MARK: - 截图/录屏

    func reloadRecordingControls() {
        let rc = config.recording
        let combo = HotKeyCenter.comboName(keyCode: UInt32(rc.hotKeyCode), modifiers: UInt32(rc.hotKeyModifiers))
        recRecorder.stringValue = combo
        recRecorder.savedName = combo
        recHotKeyHint.stringValue = ""
        recSystemAudioCheck.state = rc.captureSystemAudio ? .on : .off
        recMicCheck.state = rc.captureMicrophone ? .on : .off
        recCameraCheck.state = rc.captureCamera ? .on : .off
        recCameraCircleCheck.state = rc.cameraIsCircle ? .on : .off
        recCameraMirrorCheck.state = rc.cameraMirrored ? .on : .off
        recCameraWidthSlider.doubleValue = rc.cameraWidth
        recCameraWidthLabel.stringValue = "\(Int(rc.cameraWidth)) px"
        updateCameraControlsEnabled()
    }

    func updateCameraControlsEnabled() {
        let on = recCameraCheck.state == .on
        recCameraWidthSlider.isEnabled = on
        recCameraCircleCheck.isEnabled = on
        recCameraMirrorCheck.isEnabled = on
    }

    func reloadScreenshotControls() {
        let sc = config.screenshot
        let combo = HotKeyCenter.comboName(keyCode: UInt32(sc.hotKeyCode), modifiers: UInt32(sc.hotKeyModifiers))
        shotRecorder.stringValue = combo
        shotRecorder.savedName = combo
        shotHotKeyHint.stringValue = ""
        penWell.color = NSColor(hexString: sc.penColorHex) ?? .systemRed
        penSlider.doubleValue = sc.penWidth
        penValueLabel.stringValue = "\(Int(sc.penWidth)) px"
        mosaicSlider.doubleValue = sc.mosaicBlock
        mosaicValueLabel.stringValue = "\(Int(sc.mosaicBlock)) px"
    }

    func applyHotKey(code: UInt32, mods: UInt32) {
        settingsDebugLog("截图快捷键=\(HotKeyCenter.comboName(keyCode: code, modifiers: mods))")
        config.screenshot.hotKeyCode = Int(code)
        config.screenshot.hotKeyModifiers = Int(mods)
        save()
        let ok = HotKeyCenter.shared.register(keyCode: code, modifiers: mods, kind: .screenshot)
        shotHotKeyHint.stringValue = ok ? "" : L10n.tr("注册失败,可能被其它应用占用", "Registration failed — may be in use")
    }

    func applyRecHotKey(code: UInt32, mods: UInt32) {
        settingsDebugLog("录屏快捷键=\(HotKeyCenter.comboName(keyCode: code, modifiers: mods))")
        config.recording.hotKeyCode = Int(code)
        config.recording.hotKeyModifiers = Int(mods)
        save()
        let ok = HotKeyCenter.shared.register(keyCode: code, modifiers: mods, kind: .recording)
        recHotKeyHint.stringValue = ok ? "" : L10n.tr("注册失败,可能被其它应用占用", "Registration failed — may be in use")
    }

    @objc func toggleRecSystemAudio(_ sender: UIStyle.SwitchRow) {
        config.recording.captureSystemAudio = sender.state == .on
        save()
    }
    @objc func toggleRecMic(_ sender: UIStyle.SwitchRow) {
        config.recording.captureMicrophone = sender.state == .on
        save()
    }
    @objc func toggleRecCamera(_ sender: UIStyle.SwitchRow) {
        let on = sender.state == .on
        if on {
            switch AVCaptureDevice.authorizationStatus(for: .video) {
            case .notDetermined:
                AVCaptureDevice.requestAccess(for: .video) { granted in
                    DispatchQueue.main.async {
                        if granted {
                            self.config.recording.captureCamera = true
                            self.save()
                            self.updateCameraControlsEnabled()
                        } else {
                            sender.state = .off
                            self.config.recording.captureCamera = false
                            self.save()
                            self.updateCameraControlsEnabled()
                        }
                    }
                }
                config.recording.captureCamera = true
                save()
                updateCameraControlsEnabled()
                return
            case .denied, .restricted:
                sender.state = .off
                let alert = NSAlert()
                alert.messageText = L10n.tr("需要「摄像头」权限", "Camera Permission Required")
                alert.informativeText = L10n.tr("请到 系统设置 → 隐私与安全性 → 摄像头 中允许「FlowBox」。", "Please allow FlowBox in System Settings → Privacy & Security → Camera.")
                alert.addButton(withTitle: L10n.tr("打开系统设置", "Open System Settings"))
                alert.addButton(withTitle: L10n.tr("取消", "Cancel"))
                if alert.runModal() == .alertFirstButtonReturn,
                   let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera") {
                    NSWorkspace.shared.open(url)
                }
                return
            default: break
            }
        }
        config.recording.captureCamera = on
        save()
        updateCameraControlsEnabled()
    }
    @objc func toggleCameraCircle(_ sender: UIStyle.SwitchRow) {
        config.recording.cameraIsCircle = sender.state == .on
        save()
    }
    @objc func toggleCameraMirror(_ sender: UIStyle.SwitchRow) {
        config.recording.cameraMirrored = sender.state == .on
        save()
    }
    @objc func cameraWidthChanged(_ sender: NSSlider) {
        recCameraWidthLabel.stringValue = "\(Int(sender.doubleValue)) px"
        config.recording.cameraWidth = sender.doubleValue
        save()
    }

    @objc func penColorChanged(_ sender: NSColorWell) {
        settingsDebugLog("画笔颜色=\(sender.color.hexString)")
        config.screenshot.penColorHex = sender.color.hexString
        save()
    }

    @objc func penWidthChanged(_ sender: NSSlider) {
        penValueLabel.stringValue = "\(Int(sender.doubleValue)) px"
        config.screenshot.penWidth = sender.doubleValue
        save()
    }

    @objc func mosaicChanged(_ sender: NSSlider) {
        mosaicValueLabel.stringValue = "\(Int(sender.doubleValue)) px"
        config.screenshot.mosaicBlock = sender.doubleValue
        save()
    }
}

/// 设置窗口：在窗口层拦截 ⌘1–⌘7 切换分类
/// （accessory 应用没有主菜单栏，菜单项 keyEquivalent 不会生效；
///   不用替换 contentView 的方式接按键——替换会触发 NSWindow 惰性重设 fitting 尺寸，压塌用户调过的窗口）
final class SettingsWindow: NSWindow {
    weak var keyHandler: SettingsWindowController?

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if let handler = keyHandler,
           event.modifierFlags.contains(.command),
           let characters = event.charactersIgnoringModifiers,
           let first = characters.first, first.isNumber, first.isASCII,
           let digit = Int(String(first)),
           (1...7).contains(digit) {
            handler.selectCategory(digit - 1)
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}
