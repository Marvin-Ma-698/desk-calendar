import AppKit
import Core
import SwiftUI
import UniformTypeIdentifiers

/// AI 助手的窗口：对话，和下面的输入框
struct ChatPanel: View {
    @ObservedObject var chat: Assistant
    @ObservedObject var cal: CalendarStore
    var openSettings: () -> Void = {}, openEvent: (CalEvent) -> Void = { _ in }, fold: () -> Void = {}
    @Environment(\.skin) private var skin
    @State private var height: CGFloat = InputBox.line
    @State private var aimed = false
    @State private var spelling = false
    /// 正在看原文的那一封
    @State private var reading: String?
    static let width: CGFloat = 384, height: CGFloat = 560

    var body: some View {
        VStack(spacing: 0) {
            let top = skin.onField
            HStack(spacing: 2) {
                Image(systemName: "sparkles").font(13, .semibold).padding(.trailing, 5)
                Text(L("AI 助手")).font(15, .semibold).padding(.trailing, 2)
                source
                Spacer()
                if !chat.lines.isEmpty { Button(L("清空")) { chat.clear() }.help(L("清空对话。已经加进日历的不受影响")) }
                Button(action: fold) { Image(systemName: "chevron.compact.down").font(15, .semibold) }.help(L("收起（Esc）"))
            }.buttonStyle(Ghost()).padding(.leading, 18).padding(.trailing, 10).frame(height: 50).foregroundStyle(top.text)
                .background(alignment: .top) { if Festive.on { FirBand(band: .init(garland: false)).frame(height: 58) } }.environment(\.skin, top)
            if chat.lines.isEmpty { welcome } else { talk }
            input.padding(12)
        }
        .foregroundStyle(Ink.text)
        .overlay { if aimed { RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(skin.tint.fill, style: StrokeStyle(lineWidth: 2, dash: [7, 5])).padding(5).allowsHitTesting(false) } }
        .onDrop(of: [.fileURL, .image], isTargeted: $aimed) { chat.receive($0) }
    }

    /// 现在用的模型，点开可以换
    private var source: some View {
        Menu {
            Picker(L("用哪个模型回答"), selection: Binding(get: { chat.config.provider }, set: chat.use)) {
                ForEach(chat.choices) { p in Text(p.isLocal ? L("本机（不联网）") : p.needsKey ? p.name + L("（API key）") : p.name).tag(p.id) }
            }.pickerStyle(.inline).labelsHidden()
            Divider()
            Button(L("登录订阅、换别的模型…"), action: openSettings)
        } label: { HStack(spacing: 3) { Text(chat.name.count > 24 ? chat.name.prefix(12) + "…" + chat.name.suffix(10) : chat.name); Image(systemName: "chevron.down").font(8, .bold) } }
            .menuStyle(.button).buttonStyle(Ghost()).menuIndicator(.hidden).fixedSize().help(L("换一个模型"))
    }

    // MARK: 还没有说话时

    private var samples: [String] { [L("明天下午三点开组会"), L("下周有什么安排？"), chat.boxes.isEmpty ? L("把组会改到四点") : L("查一下邮件里面试的时间")] }
    private var welcome: some View {
        VStack(alignment: .leading, spacing: 9) {
            Spacer()
            Text(L("要加什么日程？")).font(20, .semibold)
            Text(L("直接说，或者把截图、海报、车票贴进来。\n\(chat.config.source.isLocal ? L("本机", en: "this Mac") : chat.name + L(" ", en: ""))回答，") + chat.whereTo).font(13).lineSpacing(3).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true).padding(.bottom, 6)
            ForEach(samples, id: \.self) { t in
                Button { chat.draft = t } label: { Text(t).font(13).foregroundStyle(Ink.text).padding(.horizontal, 12).frame(height: 30).background(Capsule().fill(Ink.tile)).contentShape(Capsule()) }.buttonStyle(.plain)
            }
            if !chat.ready {
                Button(L("先选好模型，填上 API key"), action: openSettings).buttonStyle(Pill(main: true)).padding(.top, 8)
            }
        }.padding(.horizontal, 20).padding(.bottom, 8).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    // MARK: 对话

    private var talk: some View {
        ScrollViewReader { sv in
            ScrollView(showsIndicators: false) { // 接了鼠标时滚动条会占地方，消息一多，整列就往左跳一下
                VStack(alignment: .leading, spacing: 16) {
                    ForEach(chat.lines) { line($0) }
                    if chat.busy {
                        HStack(spacing: 8) { ProgressView().controlSize(.small); Text(chat.doing ?? (chat.lines.last { $0.who == .me }?.pictures.isEmpty == false ? L("正在看图…") : L("正在想…"))).font(13).foregroundStyle(Ink.soft) }
                    }
                    Color.clear.frame(height: 1).id("end")
                }.padding(.horizontal, 18).padding(.top, 6).frame(maxWidth: .infinity, alignment: .leading)
            }
            .defaultScrollAnchor(.bottom)
            .onChange(of: chat.lines.count) { sv.scrollTo("end", anchor: .bottom) }
        }.frame(maxHeight: .infinity)
    }
    @ViewBuilder private func line(_ l: Assistant.Line) -> some View {
        switch l.who {
        case .me:
            VStack(alignment: .trailing, spacing: 6) {
                if !l.pictures.isEmpty { HStack(spacing: 6) { ForEach(Array(l.pictures.enumerated()), id: \.offset) { thumb($0.element, 84) } } }
                if !l.text.isEmpty { Text(l.text).font(13.5).textSelection(.enabled).padding(.horizontal, 12).padding(.vertical, 8).background(RoundedRectangle(cornerRadius: 15, style: .continuous).fill(Ink.fill)) }
            }.padding(.leading, 44).frame(maxWidth: .infinity, alignment: .trailing)
        case .answer:
            VStack(alignment: .leading, spacing: 9) {
                if !l.text.isEmpty { Text(l.text).font(13.5).lineSpacing(2.5).textSelection(.enabled) }
                let open = l.cards.filter { $0.kind == .add && $0.state == .asking }
                ForEach(l.cards) { card($0, main: open.count < 2) }
                if open.count > 1 { Button(L("全部加入日历（\(open.count)）")) { open.forEach(chat.confirm) }.buttonStyle(Pill(main: true)) }
                if !l.events.isEmpty { list(l.events) }
                if !l.mails.isEmpty { letters(l) }
            }.frame(maxWidth: .infinity, alignment: .leading)
        case .note: Text(l.text).font(12).foregroundStyle(Ink.faint).fixedSize(horizontal: false, vertical: true)
        case .trouble:
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(l.text).font(13).foregroundStyle(Ink.soft).textSelection(.enabled)
                if l.id == chat.lines.last?.id, !chat.busy, chat.canRetry { Button(L("再试一次")) { chat.again() }.buttonStyle(Pill()) }
            }
        }
    }
    private func thumb(_ i: NSImage, _ side: CGFloat) -> some View {
        Image(nsImage: i).resizable().scaledToFill().frame(width: side, height: side).clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(.primary.opacity(0.1), lineWidth: 0.5) }
    }

    /// 一件对日历做的事：是什么、什么时候，下面是确认或撤销
    /// main：“加入日历”要不要醒目。下面有“全部加入日历”时，醒目的是那个
    private func card(_ k: Assistant.Card, main: Bool) -> some View {
        let notes = k.mail == nil ? k.event.notes : k.event.notes.components(separatedBy: "\n").filter { !AppModel.isSource($0) }.joined(separator: "\n") // 是哪封信，下面写着
        let live = k.state == .done && k.kind != .delete ? chat.current(k.new!) : nil, back = k.kind == .change && k.state == .undone, e = live ?? (back ? k.old! : k.event), gone = k.state == .undone && k.kind == .add || k.state == .done && k.kind == .delete
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 11) {
                Badge(e, size: 26, soft: gone || k.state == .skipped)
                VStack(alignment: .leading, spacing: 2) {
                    Text(e.holiday?.name ?? e.title).font(14, .semibold).strikethrough(gone).fixedSize(horizontal: false, vertical: true)
                    if k.kind == .change, !back, let o = k.old, let n = k.new, o.title != n.title { Text(o.title).font(12.5).strikethrough().foregroundStyle(Ink.faint).fixedSize(horizontal: false, vertical: true) }
                    if let h = e.holiday { Text(h.place(h.work)).font(12.5).foregroundStyle(Ink.soft) }
                    if k.kind == .change, !back, let o = k.old, let n = k.new, chat.when(o) != chat.when(n) { Text(chat.when(o)).font(12.5).monospacedDigit().strikethrough().foregroundStyle(Ink.faint) }
                    Text(chat.when(e)).font(12.5).monospacedDigit().foregroundStyle(Ink.soft)
                    if !e.location.isEmpty { Label(e.location, systemImage: "mappin.and.ellipse").labelStyle(Place()).font(12).foregroundStyle(Ink.soft).lineLimit(2) }
                    if !notes.isEmpty, k.kind == .add { Text(notes).font(12).foregroundStyle(Ink.faint).lineLimit(3) }
                }.opacity(gone ? 0.55 : 1)
            }
            if let t = k.failed ?? k.note { Text(t).font(12).foregroundStyle(k.failed == nil ? Ink.orange : Ink.red).fixedSize(horizontal: false, vertical: true) }
            HStack(spacing: 7) {
                switch k.state {
                case .asking:
                    Button(k.kind == .add ? L("加入日历") : k.kind == .change ? L("确认修改") : L("确认删除")) { chat.confirm(k) }.buttonStyle(Pill(main: main || k.kind != .add))
                    Button(k.kind == .add ? L("不用") : k.kind == .change ? L("不改") : L("保留")) { chat.skip(k) }.buttonStyle(Pill())
                case .done:
                    if live == nil && k.kind != .delete { state(L("已经不在日历里了")) } else {
                        state(k.kind == .add ? L("已加入日历") : k.kind == .change ? L("已改好") : L("已删除"), "checkmark.circle.fill"); Spacer(minLength: 0)
                        if let live { Button(L("修改")) { openEvent(live) }.buttonStyle(Pill()) }
                        Button(L("撤销")) { chat.undo(k) }.buttonStyle(Pill())
                    }
                case .undone: state(k.kind == .add ? L("已撤销") : k.kind == .change ? L("已改回原来的") : L("已放回日历"), "arrow.uturn.backward")
                case .skipped: if k.note == nil { state(L("没有改动")) }
                case .had: state(L("日历里已经有了"), "calendar"); Spacer(minLength: 0); Button(L("查看")) { openEvent(chat.current(e) ?? e) }.buttonStyle(Pill())
                }
            }
        }
        .padding(13).frame(maxWidth: .infinity, alignment: .leading).background(RoundedRectangle(cornerRadius: 15, style: .continuous).fill(Ink.tile))
    }
    private func state(_ t: String, _ icon: String? = nil) -> some View {
        HStack(spacing: 5) { if let icon { Image(systemName: icon).font(12).foregroundStyle(icon.hasPrefix("checkmark") ? Ink.green : Ink.faint) }; Text(t).font(12.5, .medium).foregroundStyle(Ink.soft) }.frame(height: 26)
    }
    /// 查到的日程，每天开头写上日期
    private func list(_ l: [CalEvent]) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            ForEach(Array(l.enumerated()), id: \.offset) { i, e in
                Button { openEvent(chat.current(e) ?? e) } label: {
                    HStack(spacing: 9) {
                        Text(i > 0 && Calendar.current.isDate(l[i - 1].start, inSameDayAs: e.start) ? "" : Fmt.md.string(from: e.start)).font(12).monospacedDigit().foregroundStyle(Ink.soft).frame(width: 56, alignment: .leading)
                        Text(e.allDay ? L("全天") : Fmt.time.string(from: e.start)).font(12).monospacedDigit().foregroundStyle(Ink.soft).frame(width: 34, alignment: .leading)
                        Badge(e, size: 20)
                        Text(e.holiday?.name ?? e.title).font(13.5, .medium).lineLimit(1)
                        Spacer(minLength: 0)
                        if let h = e.holiday { Text(h.place(h.work)).font(12).foregroundStyle(Ink.soft).fixedSize() }
                    }
                }.buttonStyle(Row()).help(e.tip)
            }
        }
    }

    /// 根据哪几封信回答的。点一封看原文
    private func letters(_ l: Assistant.Line) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(L("来自邮件")).font(12).foregroundStyle(Ink.faint).padding(.bottom, 2)
            ForEach(l.mails) { m in
                let id = "\(l.id)|\(m.id)"
                Button { reading = id } label: {
                    HStack(spacing: 9) {
                        Image(systemName: "envelope").font(12).foregroundStyle(Ink.soft).frame(width: 20)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(m.subject).font(13, .medium).lineLimit(1)
                            Text(Self.sender(m.from) + " · " + m.box).font(11.5).foregroundStyle(Ink.soft).lineLimit(1)
                        }
                        Spacer(minLength: 6)
                        Text(Fmt.md.string(from: m.date)).font(12).monospacedDigit().foregroundStyle(Ink.soft).fixedSize()
                    }.padding(.vertical, 3)
                }.buttonStyle(Row()).help(L("看原文"))
                    .popover(isPresented: Binding(get: { reading == id }, set: { if !$0, reading == id { reading = nil } }), arrowEdge: .trailing) { LetterView(c: Candidate(m)) }
            }
        }
    }
    /// 示例大学 <a@example.edu> → 示例大学
    static func sender(_ s: String) -> String {
        let n = (s.components(separatedBy: "<")[0]).trimmingCharacters(in: CharacterSet(charactersIn: "\" ")); return n.isEmpty ? s.trimmingCharacters(in: CharacterSet(charactersIn: "<> ")) : n
    }

    // MARK: 输入

    private var input: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !chat.pictures.isEmpty {
                HStack(spacing: 8) {
                    ForEach(chat.pictures) { p in
                        thumb(p.small, 52).overlay(alignment: .topTrailing) {
                            Button { chat.drop(p) } label: { Image(systemName: "xmark").font(8, .bold).foregroundStyle(Ink.card).frame(width: 16, height: 16).background(Circle().fill(Ink.text)) }.buttonStyle(.plain).padding(3).help(L("不发这一张"))
                        }
                    }
                }.padding(.top, 2)
            }
            InputBox(text: $chat.draft, height: $height, spelling: $spelling, send: { chat.send() }, attach: { chat.attach($0) }, fold: fold).frame(height: height)
                .overlay(alignment: .topLeading) { if chat.draft.isEmpty, !spelling { Text(chat.pictures.isEmpty ? L("说一句话，或者粘贴截图") : L("可以补充一句，也可以直接发送")).font(13.5).foregroundStyle(Ink.faint).allowsHitTesting(false) } }
            HStack(spacing: 0) {
                Button(action: choose) { Image(systemName: "photo").font(13.5, .medium) }.buttonStyle(Ghost()).help(L("选择图片。也可以粘贴或拖进来")).padding(.leading, -6)
                Spacer()
                Button { chat.busy ? chat.stop() : chat.send() } label: {
                    let on = chat.busy || chat.canSend
                    Image(systemName: chat.busy ? "stop.fill" : "arrow.up").font(chat.busy ? 10 : 13, .bold).foregroundStyle(on ? skin.tint.on : Ink.faint).frame(width: 28, height: 28).background(Circle().fill(on ? skin.tint.fill : Ink.fill)).contentShape(Circle())
                }.buttonStyle(.plain).disabled(!chat.busy && !chat.canSend).help(chat.busy ? L("停下") : L("发送（回车）"))
            }.frame(height: 28)
        }
        .padding(.horizontal, 13).padding(.top, 11).padding(.bottom, 9)
        .background(RoundedRectangle(cornerRadius: 17, style: .continuous).fill(Ink.tile)).overlay { RoundedRectangle(cornerRadius: 17, style: .continuous).strokeBorder(Ink.line, lineWidth: 1).allowsHitTesting(false) }
    }
    private func choose() {
        let p = NSOpenPanel(); p.allowedContentTypes = [.image]; p.allowsMultipleSelection = true; p.message = L("选要交给助手看的图片")
        if p.runModal() == .OK { chat.attach(p.urls.compactMap { try? Data(contentsOf: $0) }) }
    }
}

extension Candidate {
    /// 只是为了显示这封信的原文
    init(_ m: FoundMail) {
        self.init(title: m.subject, start: m.date, end: m.date, allDay: false, kind: .mail, sourceKey: m.key, sourceTitle: m.subject, sourceLink: m.link, snippet: "", lowConfidence: false)
        mail = MailText(from: m.from, date: m.date, text: m.text)
    }
}

private struct Place: LabelStyle {
    func makeBody(configuration c: Configuration) -> some View { HStack(alignment: .firstTextBaseline, spacing: 4) { c.icon.font(.system(size: 10)); c.title } }
}

/// 输入框。系统自带的不能粘贴图片，所以自己包一层：回车发送，Shift+回车换行，Esc 收起
struct InputBox: NSViewRepresentable {
    @Binding var text: String
    @Binding var height: CGFloat
    /// 正在用输入法拼字：字还没定下来，text 还是空的，但框里已经有字了，提示要让开
    @Binding var spelling: Bool
    let send: () -> Void, attach: ([Data]) -> Void, fold: () -> Void
    static let line: CGFloat = 18, most: CGFloat = 126

    func makeCoordinator() -> Typing { Typing(self) }
    func makeNSView(context: Context) -> NSScrollView {
        let v = PasteText(usingTextLayoutManager: false), s = NSScrollView()
        v.delegate = context.coordinator; v.isRichText = false; v.allowsUndo = true; v.drawsBackground = false; v.font = .systemFont(ofSize: 13.5); v.textColor = Ink.nsText; v.insertionPointColor = Ink.nsText
        v.textContainerInset = .zero; v.textContainer?.lineFragmentPadding = 0; v.isVerticallyResizable = true; v.isHorizontallyResizable = false; v.autoresizingMask = .width; v.textContainer?.widthTracksTextView = true
        v.isAutomaticQuoteSubstitutionEnabled = false; v.isAutomaticDashSubstitutionEnabled = false; v.isAutomaticTextReplacementEnabled = false; v.isAutomaticSpellingCorrectionEnabled = false; v.isContinuousSpellCheckingEnabled = false
        v.setAccessibilityLabel(L("对助手说")); v.spelled = { [weak c = context.coordinator, unowned v] in c?.spelled(v) }
        s.documentView = v; s.drawsBackground = false; s.hasVerticalScroller = true; s.autohidesScrollers = true; s.scrollerStyle = .overlay; s.borderType = .noBorder
        // 写了一半收起、再打开时，文字先到、宽度后到，要重新量高度
        s.contentView.postsFrameChangedNotifications = true
        NotificationCenter.default.addObserver(context.coordinator, selector: #selector(Typing.resized(_:)), name: NSView.frameDidChangeNotification, object: s.contentView)
        return s
    }
    func updateNSView(_ s: NSScrollView, context: Context) {
        context.coordinator.box = self
        let v = s.documentView as! PasteText; v.attach = attach
        // 正在用输入法拼字时不能动它
        if v.string != text, !v.hasMarkedText() { v.string = text; v.setSelectedRange(NSRange(location: (text as NSString).length, length: 0)); context.coordinator.measure(v) }
    }

    @MainActor final class Typing: NSObject, NSTextViewDelegate {
        var box: InputBox
        init(_ b: InputBox) { box = b }
        func textDidChange(_ n: Notification) { let v = n.object as! NSTextView; if box.text != v.string { box.text = v.string }; measure(v) }
        func spelled(_ v: NSTextView) {
            let on = v.hasMarkedText(); if on != box.spelling { box.spelling = on }
            if !on, box.text != v.string { box.text = v.string } // 拼到一半点了别处，拼好的字母也算数
            measure(v)
        }
        @objc func resized(_ n: Notification) { ((n.object as? NSClipView)?.documentView as? NSTextView).map(measure) }
        func measure(_ v: NSTextView) {
            guard let m = v.layoutManager, let c = v.textContainer, c.size.width > 1 else { return }
            m.ensureLayout(for: c); let h = min(InputBox.most, max(InputBox.line, m.usedRect(for: c).height.rounded(.up)))
            if h != box.height { DispatchQueue.main.async { self.box.height = h } } // 不能在更新界面的中途改
        }
        func textView(_ v: NSTextView, doCommandBy s: Selector) -> Bool {
            switch s {
            case #selector(NSResponder.insertNewline(_:)):
                if NSApp.currentEvent?.modifierFlags.contains(.shift) == true { v.insertNewlineIgnoringFieldEditor(nil) } else { box.send() }
            case #selector(NSResponder.cancelOperation(_:)): box.fold()
            default: return false
            }
            return true
        }
    }
}

/// 能粘贴图片的文本框
final class PasteText: NSTextView {
    var attach: ([Data]) -> Void = { _ in }
    /// 输入法拼的字母变了，或者定下来了。拼字时系统不发文字改变的通知
    var spelled: () -> Void = {}
    override func setMarkedText(_ s: Any, selectedRange a: NSRange, replacementRange b: NSRange) { super.setMarkedText(s, selectedRange: a, replacementRange: b); spelled() }
    override func unmarkText() { super.unmarkText(); spelled() }
    override func insertText(_ s: Any, replacementRange r: NSRange) { super.insertText(s, replacementRange: r); spelled() }
    override func paste(_ sender: Any?) {
        let l = Assistant.pictures(on: .general)
        if l.isEmpty { pasteAsPlainText(sender) } else { attach(l) }
    }
    override func validateUserInterfaceItem(_ i: NSValidatedUserInterfaceItem) -> Bool {
        i.action == #selector(paste(_:)) ? NSPasteboard.general.availableType(from: [.string, .png, .tiff, .fileURL]) != nil : super.validateUserInterfaceItem(i)
    }
    /// 文件和图片交给外面的窗口接，这里只接文字
    override var acceptableDragTypes: [NSPasteboard.PasteboardType] { [.string] }
}

/// 助手的窗口：没有标题栏，能打字；用别的 app 时不收起
final class ChatWindow: NSWindow {
    var fold: () -> Void = {}
    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { fold() }
    override func performClose(_ sender: Any?) { fold() }
    /// 没有标题栏的窗口，菜单里的“关闭”（⌘W）本来是灰的
    override func validateMenuItem(_ i: NSMenuItem) -> Bool { i.action == #selector(performClose(_:)) || super.validateMenuItem(i) }
    override func keyDown(with e: NSEvent) { if e.keyCode == 53 { fold() } else { super.keyDown(with: e) } }
    /// 光标放进输入框
    func aim() { contentView?.layoutSubtreeIfNeeded(); func find(_ v: NSView) -> PasteText? { v as? PasteText ?? v.subviews.lazy.compactMap(find).first }; if let t = contentView.flatMap(find) { makeFirstResponder(t) } }
}
