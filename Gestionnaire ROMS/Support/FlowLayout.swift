import SwiftUI

/// Range ses éléments à la suite et passe à la ligne quand la largeur manque : rien n'est coupé.
struct FlowLayout: Layout {
    var spacing: CGFloat = 20
    var lineSpacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(width: proposal.width ?? .infinity, subviews: subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (subview, origin) in zip(subviews, arrange(width: bounds.width, subviews: subviews).origins) {
            subview.place(at: CGPoint(x: bounds.minX + origin.x, y: bounds.minY + origin.y), proposal: .unspecified)
        }
    }

    private func arrange(width: CGFloat, subviews: Subviews) -> (size: CGSize, origins: [CGPoint]) {
        var origins: [CGPoint] = []
        var x: CGFloat = 0, y: CGFloat = 0, lineHeight: CGFloat = 0, widest: CGFloat = 0
        var line: [Int] = [], heights: [CGFloat] = []
        // Éléments de hauteurs différentes : centrés sur leur ligne.
        func centerLine() {
            for index in line { origins[index].y += (lineHeight - heights[index]) / 2 }
            line = []
        }
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width {
                centerLine()
                x = 0
                y += lineHeight + lineSpacing
                lineHeight = 0
            }
            line.append(origins.count)
            heights.append(size.height)
            origins.append(CGPoint(x: x, y: y))
            x += size.width + spacing
            lineHeight = max(lineHeight, size.height)
            widest = max(widest, x - spacing)
        }
        centerLine()
        return (CGSize(width: widest, height: y + lineHeight), origins)
    }
}
