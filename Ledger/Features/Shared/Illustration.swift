import SwiftUI

/// Flat vector drawings on a 100 × 100 grid.
struct Illustration: View {
    enum Kind {
        case wallet, sent, cloud
    }

    let kind: Kind

    var body: some View {
        Canvas { context, size in
            let scale = min(size.width, size.height) / 100
            context.translateBy(x: (size.width - 100 * scale) / 2, y: (size.height - 100 * scale) / 2)
            context.scaleBy(x: scale, y: scale)
            let pen = Pen(context: context)
            pen.dot(50, 52, 44, 0xFFE3CF)
            switch kind {
            case .wallet: pen.wallet()
            case .sent: pen.sent()
            case .cloud: pen.cloud()
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

private struct Pen {
    let context: GraphicsContext

    func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ hex: UInt32, r: CGFloat = 0) {
        let path = Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: r)
        context.fill(path, with: .color(Color(hex: hex)))
    }

    func dot(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ hex: UInt32) {
        let path = Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
        context.fill(path, with: .color(Color(hex: hex)))
    }

    func line(_ points: [CGPoint], _ hex: UInt32, width: CGFloat) {
        var path = Path()
        path.addLines(points)
        context.stroke(
            path,
            with: .color(Color(hex: hex)),
            style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round)
        )
    }

    func rotated(_ degrees: Double, around x: CGFloat, _ y: CGFloat, _ draw: (Pen) -> Void) {
        var copy = context
        copy.translateBy(x: x, y: y)
        copy.rotate(by: .degrees(degrees))
        copy.translateBy(x: -x, y: -y)
        draw(Pen(context: copy))
    }

    func coin(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) {
        dot(x, y, r, 0xF2A93B)
        dot(x, y, r * 0.74, 0xFFCB66)
        rect(x - r * 0.12, y - r * 0.4, r * 0.24, r * 0.8, 0xF2A93B, r: r * 0.12)
    }

    func wallet() {
        rotated(-10, around: 42, 34) {
            $0.rect(22, 20, 44, 30, 0x8587EE, r: 4)
            $0.rect(22, 27, 44, 5, 0x4A4BA8)
        }
        rotated(7, around: 58, 34) {
            $0.rect(36, 22, 42, 28, 0x6BBF59, r: 4)
            $0.rect(41, 28, 14, 3, 0xD3F0CB, r: 1.5)
        }
        rect(16, 36, 68, 44, 0xC9653A, r: 9)
        rect(16, 44, 68, 36, 0xE37B48, r: 9)
        rect(60, 54, 28, 16, 0xC9653A, r: 8)
        dot(69, 62, 3.6, 0xFFD873)
        coin(20, 82, 9)
        coin(34, 87, 7)
    }

    func sent() {
        rotated(-8, around: 50, 50) {
            $0.rect(16, 32, 64, 40, 0x58A84A, r: 6)
            $0.rect(20, 36, 56, 32, 0x8AD06F, r: 4)
            $0.dot(48, 52, 10, 0xD3F0CB)
        }
        coin(24, 78, 10)
        dot(74, 72, 16, 0xFFFFFF)
        dot(74, 72, 13, 0x0B7A5C)
        line([CGPoint(x: 68, y: 72), CGPoint(x: 72.5, y: 76.5), CGPoint(x: 80.5, y: 67.5)], 0xFFFFFF, width: 3.5)
    }

    func cloud() {
        dot(36, 52, 15, 0xFFFFFF)
        dot(54, 44, 19, 0xFFFFFF)
        dot(70, 54, 13, 0xFFFFFF)
        rect(24, 50, 58, 17, 0xFFFFFF, r: 8.5)
        line([CGPoint(x: 44, y: 44), CGPoint(x: 58, y: 58)], 0xE2513D, width: 5)
        line([CGPoint(x: 58, y: 44), CGPoint(x: 44, y: 58)], 0xE2513D, width: 5)
        for x in [36.0, 50, 64] {
            line([CGPoint(x: x, y: 74), CGPoint(x: x - 3, y: 81)], 0x5A97F2, width: 3.5)
        }
    }
}

/// An empty, failed or finished screen: a drawing, what happened and what to do next.
struct IllustratedMessage<Actions: View>: View {
    let kind: Illustration.Kind
    let title: String
    var message: String?
    @ViewBuilder var actions: Actions

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 10) {
                    Illustration(kind: kind)
                        .frame(width: 150, height: 150)
                        .padding(.bottom, 6)
                    Text(title)
                        .font(.title3.weight(.semibold))
                        .accessibilityAddTraits(.isHeader)
                    if let message {
                        Text(message)
                            .font(.subheadline)
                            .foregroundStyle(Theme.textSecondary)
                    }
                    actions.padding(.top, 8)
                }
                .multilineTextAlignment(.center)
                .padding(24)
                // Centered when it fits; scrolls at the largest text sizes.
                .frame(maxWidth: .infinity, minHeight: geometry.size.height)
            }
        }
    }
}

extension IllustratedMessage where Actions == EmptyView {
    init(kind: Illustration.Kind, title: String, message: String? = nil) {
        self.init(kind: kind, title: title, message: message) { EmptyView() }
    }
}
