import SwiftUI

public struct CategoryBadge: View {
    public let symbolName: String
    public let colorHex: String
    public var size: CGFloat = 40

    public init(symbolName: String, colorHex: String, size: CGFloat = 40) {
        self.symbolName = symbolName
        self.colorHex = colorHex
        self.size = size
    }

    public var body: some View {
        let color = Color(hex: colorHex)
        ZStack {
            Circle()
                .fill(
                    LinearGradient(
                        colors: [color.opacity(0.32), color.opacity(0.14)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay(
                    Circle()
                        .strokeBorder(color.opacity(0.45), lineWidth: 1)
                )
            Image(systemName: symbolName)
                .font(.system(size: size * 0.44, weight: .semibold))
                .foregroundStyle(color)
        }
        .frame(width: size, height: size)
    }
}

public enum CurrencyFormatter {
    public static func symbol(for code: String) -> String {
        SupportedCurrency(rawValue: code.uppercased())?.symbol ?? "\(code.uppercased()) "
    }

    public static func format(_ amount: Double, currency: String, showPlus: Bool = false) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = currency.uppercased() == "JPY" ? 0 : 2
        formatter.maximumFractionDigits = currency.uppercased() == "JPY" ? 0 : 2

        let absVal = abs(amount)
        let numStr = formatter.string(from: NSNumber(value: absVal)) ?? String(format: "%.2f", absVal)
        let sym = symbol(for: currency)
        if amount < 0 {
            return "-\(sym)\(numStr)"
        }
        return showPlus ? "+\(sym)\(numStr)" : "\(sym)\(numStr)"
    }
}
