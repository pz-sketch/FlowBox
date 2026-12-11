import AppKit
import Vision
import SharedCore

// MARK: - OCRService

/// 端侧文字识别:基于 Vision VNRecognizeTextRequest(离线、Neural Engine 加速)
/// 无需打包模型,零体积增量;支持中英,macOS 13+ 可用
enum OCRService {

    /// 识别 CGImage 中的文字,后台队列执行,主线程回调
    static func recognize(cgImage: CGImage, completion: @escaping (Result<String, Error>) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            do {
                let text = try recognizeSync(cgImage: cgImage)
                DispatchQueue.main.async { completion(.success(text)) }
            } catch {
                DispatchQueue.main.async { completion(.failure(error)) }
            }
        }
    }

    /// 同步识别(已在后台队列中)
    static func recognizeSync(cgImage: CGImage) throws -> String {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        // 优先中文(简/繁)+英文;系统会自动回退
        request.recognitionLanguages = ["zh-Hans", "zh-Hant", "en-US"]
        if #available(macOS 13.0, *) {
            // revision 3 为 macOS 13+ 最准的版本
            request.revision = 3
        }
        // macOS 14+ 支持自动语言检测,可选
        if #available(macOS 14.0, *) {
            // 保持手动语言列表,自动检测会与列表取交集,更稳
        }

        let handler = VNImageRequestHandler(cgImage: cgImage, orientation: .up, options: [:])
        try handler.perform([request])

        guard let observations = request.results else { return "" }
        let lines = observations.compactMap { $0.topCandidates(1).first?.string }
        // 保留行分隔,便于复制后保持版式
        return lines.joined(separator: "\n")
    }
}

// MARK: - OCR 结果浮层

/// 识别完成后展示可复制文本的浮层:白底卡片+可滚动文本+复制/关闭
final class OCRResultWindow: NSPanel {

    private var onClose: (() -> Void)?
    private var resultTextView: NSTextView?

    static func show(text: String, at center: NSPoint) {
        let window = OCRResultWindow(text: text, center: center)
        window.orderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    private init(text: String, center: NSPoint) {
        let width: CGFloat = 480
        let maxHeight: CGFloat = 440
        let minHeight: CGFloat = 190

        // 预估文本高度
        let font = UIStyle.Text.reading()
        let textWidth = width - 48
        let attr = [NSAttributedString.Key.font: font]
        let bounding = (text as NSString).boundingRect(
            with: NSSize(width: textWidth, height: 2000),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: attr
        )
        let textHeight = ceil(bounding.height) + 24
        let panelHeight = min(max(textHeight + 104, minHeight), maxHeight)

        let rect = NSRect(x: center.x - width / 2, y: center.y - panelHeight / 2, width: width, height: panelHeight)
        super.init(contentRect: rect, styleMask: [.borderless, .nonactivatingPanel, .resizable], backing: .buffered, defer: false)
        level = NSWindow.Level(rawValue: NSWindow.Level.screenSaver.rawValue + 3)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        minSize = NSSize(width: 340, height: 170)
        isMovableByWindowBackground = true
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        isReleasedWhenClosed = false

        let container = UIStyle.LayerBackedView(frame: NSRect(x: 0, y: 0, width: width, height: panelHeight))
        container.fill = UIStyle.Palette.card
        container.stroke = UIStyle.Palette.cardBorder
        container.strokeWidth = 1
        container.radius = UIStyle.Metrics.radiusL
        container.layer?.masksToBounds = true
        UIStyle.attachAppearanceKick(to: container)

        // 顶部状态栏：图标 + 标题 + 已复制徽标
        let headerRow = UIStyle.hStack(spacing: UIStyle.Metrics.sp8)
        let docIcon = NSImageView()
        if let img = NSImage(systemSymbolName: "doc.text.magnifyingglass", accessibilityDescription: nil) {
            docIcon.image = img
            docIcon.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 13, weight: .semibold)
            docIcon.contentTintColor = UIStyle.Palette.accent
        }
        headerRow.addArrangedSubview(docIcon)
        headerRow.addArrangedSubview(UIStyle.label(
            L10n.tr("文字识别结果", "OCR Result"),
            font: UIStyle.Text.title(.semibold),
            color: UIStyle.Palette.text
        ))
        headerRow.addArrangedSubview(UIStyle.statusPill(
            L10n.tr("已复制到剪贴板", "Copied"),
            color: UIStyle.Palette.success,
            background: UIStyle.Palette.successSoft
        ))
        headerRow.addArrangedSubview(UIStyle.spacer())
        container.addSubview(headerRow)

        // 文本区外框（自适应深浅色）
        let textBox = UIStyle.LayerBackedView()
        textBox.fill = UIStyle.Palette.inset
        textBox.stroke = UIStyle.Palette.hairline
        textBox.strokeWidth = 1
        textBox.radius = UIStyle.Metrics.radiusM
        textBox.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(textBox)

        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.hasHorizontalScroller = false
        scroll.autohidesScrollers = true
        scroll.borderType = .noBorder
        scroll.drawsBackground = false
        scroll.translatesAutoresizingMaskIntoConstraints = false
        textBox.addSubview(scroll)

        let textView = NSTextView(frame: NSRect(x: 0, y: 0, width: textWidth, height: textHeight))
        textView.string = text
        textView.font = font
        textView.textColor = UIStyle.Palette.text
        textView.backgroundColor = .clear
        textView.isEditable = true
        textView.isSelectable = true
        textView.isRichText = false
        textView.usesFindBar = true
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainer?.widthTracksTextView = true
        textView.textContainer?.containerSize = NSSize(width: textWidth, height: 100_000)
        textView.textContainerInset = NSSize(width: 10, height: 10)
        scroll.documentView = textView
        resultTextView = textView

        // 底部按钮行
        let footerRow = UIStyle.hStack(spacing: UIStyle.Metrics.sp8)
        footerRow.addArrangedSubview(UIStyle.label(
            L10n.tr("可直接编辑 · Enter 复制 · Esc 关闭", "Editable · Enter to copy · Esc to close"),
            font: UIStyle.Text.micro(),
            color: UIStyle.Palette.textTertiary
        ))
        footerRow.addArrangedSubview(UIStyle.spacer())

        let btnClose = UIStyle.secondaryButton(L10n.tr("关闭", "Close"), target: self, action: #selector(closeAction))
        btnClose.keyEquivalent = "\u{1b}"
        footerRow.addArrangedSubview(btnClose)

        let btnCopy = UIStyle.primaryButton(L10n.tr("复制", "Copy"), symbol: "doc.on.doc", target: self, action: #selector(copyAction))
        btnCopy.keyEquivalent = "\r"
        footerRow.addArrangedSubview(btnCopy)
        container.addSubview(footerRow)

        NSLayoutConstraint.activate([
            headerRow.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: UIStyle.Metrics.sp16),
            headerRow.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -UIStyle.Metrics.sp16),
            headerRow.topAnchor.constraint(equalTo: container.topAnchor, constant: UIStyle.Metrics.sp14),

            textBox.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: UIStyle.Metrics.sp14),
            textBox.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -UIStyle.Metrics.sp14),
            textBox.topAnchor.constraint(equalTo: headerRow.bottomAnchor, constant: UIStyle.Metrics.sp10),

            scroll.leadingAnchor.constraint(equalTo: textBox.leadingAnchor, constant: 2),
            scroll.trailingAnchor.constraint(equalTo: textBox.trailingAnchor, constant: -2),
            scroll.topAnchor.constraint(equalTo: textBox.topAnchor, constant: 2),
            scroll.bottomAnchor.constraint(equalTo: textBox.bottomAnchor, constant: -2),

            footerRow.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: UIStyle.Metrics.sp16),
            footerRow.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -UIStyle.Metrics.sp16),
            footerRow.topAnchor.constraint(equalTo: textBox.bottomAnchor, constant: UIStyle.Metrics.sp12),
            footerRow.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -UIStyle.Metrics.sp12),
        ])

        contentView = container

        // 选中全部,方便二次复制
        DispatchQueue.main.async { textView.selectAll(nil) }
    }

    @objc private func copyAction() {
        guard let t = resultTextView?.string, !t.isEmpty else { return }
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(t, forType: .string)
        ToastWindow.show(text: L10n.tr("已复制", "Copied"), at: NSPoint(x: frame.midX, y: frame.midY + 40))
    }

    @objc private func closeAction() { close() }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { close(); return } // Esc
        super.keyDown(with: event)
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}
