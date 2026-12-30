import SwiftUI

/// The raw signal as a picture: bright where it is high, dimmed where the LED stays dark.
struct DisplayField: View {
    let reading: Instrument.Reading
    @Environment(\.ledTint) private var tint

    var body: some View {
        Canvas { context, size in
            let columns: Int = Instrument.Reading.fieldWidth
            let rows: Int = Instrument.Reading.fieldHeight
            let field: [Double] = reading.field
            let lit: [Bool] = reading.lit
            guard field.count >= columns * rows, size.width > 0, size.height > 0 else { return }
            let hasLit: Bool = lit.count >= columns * rows
            let w: CGFloat = size.width / CGFloat(columns)
            let h: CGFloat = size.height / CGFloat(rows)
            for y in 0..<rows {
                for x in 0..<columns {
                    let index: Int = y * columns + x
                    let raw: Double = field[index]
                    let v: Double = raw.isFinite ? JS.clamp((raw + 1.2) / 2.4, 0, 1) : 0
                    let left: CGFloat = CGFloat(x) * w
                    let top: CGFloat = CGFloat(y) * h
                    let cell = CGRect(x: left, y: top, width: w + 0.5, height: h + 0.5)
                    let on: Bool = hasLit ? lit[index] : true
                    let color: Color = tint.heat(v)
                    context.fill(Path(cell), with: .color(on ? color : color.opacity(0.35)))
                }
            }
        }
        .background(Color.black)
        .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
        .allowsHitTesting(false)
    }
}
