import SwiftUI

/// The whole text as one long row of LED columns, and what is known about the part of it the badge shows.
struct TapeStrip {
    enum Window {
        /// Word by Word, Roll Up and Typewriter cut the text into pieces of their own: no frame is shown.
        case unknown
        /// Still, Wave and Blink show the start or the middle of the text all the time.
        case fixed
        /// Scroll moves over the text.
        case moving
    }

    /// One value for each column, bit 0 for the top row. Empty when there is nothing to show.
    let columns: [UInt16]
    let window: Window
    /// Blank columns that the badge's own strip has before the text.
    let lead: Int

    init(settings: TextSettings) {
        // The engine makes the whole text as one picture for Scroll only, so that is asked for, whatever the movement.
        var whole: TextSettings = settings
        whole.move = .scroll
        whole.inv = false
        whole.n = ""
        let strip: [UInt16] = TextPlan.of(whole).strip ?? []
        var hasInk = false
        for column in strip where column != 0 {
            hasInk = true
        }
        columns = hasInk ? strip : []
        lead = settings.inv ? 1 : 0
        switch settings.move {
        case .scroll:
            window = .moving
        case .still, .wave, .blink:
            window = .fixed
        case .words, .roll, .type:
            window = .unknown
        }
    }

    /// The columns of the text that the badge shows at a moment of the loop. Nil if none, or if that is not known.
    func shown(phase: Double, frameCount: Int) -> Range<Int>? {
        let count: Int = columns.count
        guard count > 0 else { return nil }
        var start = 0
        switch window {
        case .unknown:
            return nil
        case .fixed:
            // Centred, or from its start if it is too wide.
            start = -max((Badge.width - count) / 2, 0)
        case .moving:
            // Frame n of a scrolling text shows the 44 columns that end before column n.
            let frames: Int = max(frameCount, 1)
            let index: Int = Int((phase * Double(frames) + 1e-6).rounded(.down))
            start = min(max(index, 0), frames - 1) - Badge.width - lead
        }
        let lower: Int = max(start, 0)
        let upper: Int = min(start + Badge.width, count)
        return lower < upper ? lower..<upper : nil
    }
}

/// How the tape is wrapped into rows on the glass: 44 columns across for a short text, 88 for a long one.
struct TapeLayout {
    static let inset: CGFloat = 10
    static let top: CGFloat = 8
    /// The lowest tape that has a caption below it.
    static let captionedHeight: CGFloat = 70
    /// Empty rows of LEDs between two rows of the tape.
    static let gap = 3

    let size: CGSize
    /// The columns of the text.
    let count: Int
    /// Columns in one row of the tape.
    let perRow: Int
    /// The width and height of one LED.
    let cell: CGFloat
    /// The rows the whole text takes.
    let rows: Int
    /// The rows that fit on the glass.
    let visibleRows: Int
    /// Room for the caption, where there is one.
    let bottom: CGFloat

    init(size: CGSize, count: Int) {
        self.size = size
        self.count = count
        let perRow: Int = count > Badge.width ? 2 * Badge.width : Badge.width
        let width: CGFloat = max(size.width - 2 * TapeLayout.inset, 44)
        let bottom: CGFloat = size.height >= TapeLayout.captionedHeight ? 18 : 6
        let room: CGFloat = max(size.height - TapeLayout.top - bottom, 0)
        // One row always fits, so in a low display the LEDs are smaller.
        let cell: CGFloat = min(width / CGFloat(perRow), room / CGFloat(Badge.height))
        let rows: Int = max((count + perRow - 1) / perRow, 1)
        let pitch: CGFloat = cell * CGFloat(Badge.height + TapeLayout.gap)
        let fitting: Int = pitch > 0 ? Int(((room + cell * CGFloat(TapeLayout.gap)) / pitch + 0.001).rounded(.down)) : 1
        self.perRow = perRow
        self.cell = cell
        self.bottom = bottom
        self.rows = rows
        visibleRows = min(max(fitting, 1), rows)
    }

    /// From the top of one row to the top of the next.
    var pitch: CGFloat {
        cell * CGFloat(Badge.height + TapeLayout.gap)
    }

    var rowHeight: CGFloat {
        cell * CGFloat(Badge.height)
    }

    /// The left edge of the first column. A text shorter than one row stands in the middle.
    var left: CGFloat {
        let edge: CGFloat = (size.width - CGFloat(perRow) * cell) / 2
        guard rows == 1 else { return edge }
        let used: Int = min(count, perRow)
        return edge + CGFloat(perRow - used) * cell / 2
    }

    /// The top of the first row that shows. The rows stand in the middle of the room they have.
    var topEdge: CGFloat {
        let block: CGFloat = CGFloat(visibleRows) * pitch - cell * CGFloat(TapeLayout.gap)
        let room: CGFloat = size.height - TapeLayout.top - bottom
        return TapeLayout.top + max((room - block) / 2, 0)
    }

    /// The first row to draw, so that the row with the badge's frame is in view when the text has more rows than fit.
    func firstRow(showing window: Range<Int>?) -> Int {
        guard rows > visibleRows, let window = window else { return 0 }
        let row: Int = window.lowerBound / perRow
        return min(max(row - (visibleRows - 1) / 2, 0), rows - visibleRows)
    }

    func x(_ columnInRow: Int) -> CGFloat {
        left + CGFloat(columnInRow) * cell
    }

    func y(row: Int, first: Int) -> CGFloat {
        topEdge + CGFloat(row - first) * pitch
    }
}

/// Draws the tape: a faint band for each row, the dots of the text, and a frame around what the badge shows.
struct TapePainter {
    let strip: TapeStrip
    let layout: TapeLayout
    let tint: LEDTint
    /// The columns inside the frame.
    let window: Range<Int>?

    func draw(in context: inout GraphicsContext) {
        let count: Int = strip.columns.count
        guard count > 0, layout.cell > 0.5 else { return }
        let first: Int = layout.firstRow(showing: window)
        let last: Int = min(first + layout.visibleRows, layout.rows)
        guard first < last else { return }
        let cell: CGFloat = layout.cell

        var bands = Path()
        var dim = Path()
        var bright = Path()
        var glow = Path()
        for row in first..<last {
            let from: Int = row * layout.perRow
            let to: Int = min(from + layout.perRow, count)
            guard from < to else { continue }
            let top: CGFloat = layout.y(row: row, first: first)
            bands.addRect(CGRect(x: layout.x(0), y: top, width: CGFloat(to - from) * cell, height: layout.rowHeight))
            for column in from..<to {
                let bits: UInt16 = strip.columns[column]
                if bits == 0 { continue }
                let isShown: Bool = window?.contains(column) ?? false
                let x: CGFloat = layout.x(column - from)
                for led in 0..<Badge.height where (bits >> UInt16(led)) & 1 != 0 {
                    let dot = CGRect(x: x + cell * 0.1, y: top + CGFloat(led) * cell + cell * 0.1,
                                     width: cell * 0.8, height: cell * 0.8)
                    if isShown {
                        bright.addRect(dot)
                        glow.addEllipse(in: dot.insetBy(dx: -cell * 0.45, dy: -cell * 0.45))
                    } else {
                        dim.addRect(dot)
                    }
                }
            }
        }
        // Without a frame the whole text is lit; with one, the part outside it stands back.
        let rest: Double = strip.window == .unknown ? 0.85 : 0.5
        context.fill(bands, with: .color(tint.color(0.1, white: 0.1)))
        context.fill(dim, with: .color(tint.color(rest, white: 0.05)))
        context.fill(glow, with: .color(tint.on.opacity(0.22)))
        context.fill(bright, with: .color(tint.color(white: 0.2)))
        drawFrame(in: &context, first: first, last: last)
    }

    /// The frame of the badge. Where it runs over the end of a row it goes on in the next.
    private func drawFrame(in context: inout GraphicsContext, first: Int, last: Int) {
        guard let window = window else { return }
        let cell: CGFloat = layout.cell
        var frame = Path()
        for row in first..<last {
            let from: Int = row * layout.perRow
            let lower: Int = max(window.lowerBound, from)
            let upper: Int = min(window.upperBound, from + layout.perRow)
            guard lower < upper else { continue }
            let top: CGFloat = layout.y(row: row, first: first)
            let box = CGRect(x: layout.x(lower - from), y: top, width: CGFloat(upper - lower) * cell, height: layout.rowHeight)
            frame.addRect(box.insetBy(dx: -cell * 0.4, dy: -cell * 0.7))
        }
        context.stroke(frame, with: .color(tint.on.opacity(0.25)), style: StrokeStyle(lineWidth: 4))
        context.stroke(frame, with: .color(tint.line), style: StrokeStyle(lineWidth: 1.5))
    }
}

/// The tape under the text line: the whole text as LED dots, wrapped into rows, with the part the badge shows framed.
struct TextTape: View {
    let model: LabModel
    let settings: TextSettings
    let readout: Readout?

    @Environment(\.ledTint) private var tint
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        let strip = TapeStrip(settings: settings)
        let frameCount: Int = model.design.frameCount
        let interval: Double = model.frameInterval
        let paused: Bool = strip.window != .moving || !model.isAnimating || scenePhase != .active
        GeometryReader { proxy in
            tape(layout: TapeLayout(size: proxy.size, count: strip.columns.count), strip: strip,
                 frameCount: frameCount, interval: interval, paused: paused)
                .overlay(alignment: .bottomLeading) {
                    if proxy.size.height >= TapeLayout.captionedHeight {
                        GlassCaption(text: caption(strip))
                            .padding(.horizontal, 10)
                            .padding(.bottom, 6)
                    }
                }
        }
        .overlay(alignment: .topLeading) {
            ReadoutPlate(readout: readout)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Text as LEDs"))
        .accessibilityValue(Text(spoken(strip)))
    }

    private func tape(layout: TapeLayout, strip: TapeStrip, frameCount: Int, interval: Double, paused: Bool) -> some View {
        TimelineView(.animation(minimumInterval: interval, paused: paused)) { timeline in
            picture(layout: layout, strip: strip, frameCount: frameCount, date: timeline.date)
        }
    }

    /// The tape at one moment of the loop.
    private func picture(layout: TapeLayout, strip: TapeStrip, frameCount: Int, date: Date) -> some View {
        // Among several layers the text may run through its own loop more than once.
        let phase: Double = model.art.phase(ofLayer: model.selectedLayer, at: model.phase(at: date))
        let window: Range<Int>? = strip.shown(phase: phase, frameCount: frameCount)
        let painter = TapePainter(strip: strip, layout: layout, tint: tint, window: window)
        return Canvas { context, _ in
            painter.draw(in: &context)
        }
    }

    private func caption(_ strip: TapeStrip) -> String {
        let count: Int = strip.columns.count
        if count == 0 { return "NO TEXT YET" }
        if settings.usedFit == .two {
            return "TWO LINES: CAPITALS ONLY. A NEW LINE IN THE TEXT SETS THE BREAK"
        }
        let columns: String = count == 1 ? "1 COLUMN" : "\(count) COLUMNS"
        switch strip.window {
        case .moving:
            return columns + " · THE BADGE SCROLLS THE TEXT ITSELF"
        case .fixed:
            return columns + " · THE FRAME IS WHAT THE BADGE SHOWS"
        case .unknown:
            return columns + " · THE WHOLE TEXT"
        }
    }

    private func spoken(_ strip: TapeStrip) -> String {
        let count: Int = strip.columns.count
        if count == 0 { return "No text yet" }
        return "\(count) columns of 44 on the badge"
    }
}

/// The display for a text: at the top the line to type in, below it the tape.
/// The line is a system text field in the lettering of a display, so that typing, dictation and VoiceOver work as everywhere.
struct TextDisplay: View {
    let model: LabModel
    var readout: Readout?
    /// Told when the keyboard comes and goes, so that the panel can make room; its DONE key sends the keyboard away.
    var state: PanelState?

    @Environment(\.ledTint) private var tint
    @FocusState private var isFocused: Bool
    @State private var draft: String

    init(model: LabModel, readout: Readout?, state: PanelState? = nil) {
        self.model = model
        self.readout = readout
        self.state = state
        _draft = State(initialValue: model.design.x.text)
    }

    var body: some View {
        let settings: TextSettings = model.design.x
        let wantsKeyboard: Bool = state?.isTyping ?? false
        ModeGlass {
            VStack(spacing: 0) {
                line
                rule
                TextTape(model: model, settings: settings, readout: readout)
            }
        }
        .onChange(of: draft) { _, text in
            let tidy: String = TextSettings.tidy(text)
            if tidy != text { draft = tidy }
            if tidy != model.design.x.text { model.setText(tidy) }
        }
        .onChange(of: settings.text) { _, text in
            // Undo, or another design, changed the text from outside.
            if text != draft { draft = text }
        }
        .onChange(of: isFocused) { _, focused in
            if let state = state, state.isTyping != focused { state.isTyping = focused }
        }
        .onChange(of: wantsKeyboard) { _, wanted in
            if !wanted && isFocused { isFocused = false }
        }
        .onDisappear {
            // Another tab or another layer took the place of the display: the keyboard goes with it.
            isFocused = false
            if let state = state, state.isTyping { state.isTyping = false }
        }
    }

    // MARK: The text line

    private var line: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            GlassCaption(text: "TEXT")
                .accessibilityHidden(true)
            field
            clearKey
        }
        .padding(.horizontal, 10)
        .padding(.top, 9)
        .padding(.bottom, 7)
        .contentShape(Rectangle())
        .onTapGesture {
            isFocused = true
        }
    }

    /// Up to four lines, and a new line in the text is kept.
    private var field: some View {
        let lines: ClosedRange<Int> = isFocused ? 1...4 : 1...2
        let prompt: Text = Text("Type your text").foregroundColor(Panel.dim)
        return TextField("Your text", text: $draft, prompt: prompt, axis: .vertical)
            .lineLimit(lines)
            .font(Panel.mono(17))
            .foregroundStyle(Panel.lit(tint))
            .tint(tint.on)
            .focused($isFocused)
            .accessibilityLabel(Text("Text"))
    }

    @ViewBuilder
    private var clearKey: some View {
        if isFocused && !draft.isEmpty {
            Button {
                draft = ""
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Panel.dim)
                    .frame(width: 28, height: 22)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Clear Text"))
        }
    }

    /// A thin lit line between the text line and the tape.
    private var rule: some View {
        Rectangle()
            .fill(tint.color(0.35, white: 0.1))
            .frame(height: 1)
            .padding(.horizontal, 10)
            .accessibilityHidden(true)
    }
}
