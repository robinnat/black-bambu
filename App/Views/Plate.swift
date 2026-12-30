import BlackBambuCore
import SwiftUI

/// The image of the file in large: the plate fills the whole preview of the Print page (docs/DESIGN.md).
/// A background, not a scale: the plate says nothing about the real size.
struct FilePreview: View {
    let image: FileImage
    /// Its name is laid on top (`PieceName`): the part stays away from it.
    let pill: NamePill?
    /// How many round buttons, at the top right.
    let buttons: Int
    let height: CGFloat

    var body: some View {
        ZStack {
            Rectangle().fill(image.needsDarkPlate ? Theme.darkPlate : Theme.plate)
            PlateGrid()
            if image.isCutOut {
                PieceLayout(image: image, buttons: buttons) {
                    PieceView(image: image).layoutValue(key: IsPiece.self, value: true)
                    pill.hidden()
                }
            } else {
                Image(decorative: image.image, scale: 2).resizable().interpolation(.high).scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .frame(maxWidth: Theme.cardWidth - 48, maxHeight: height - 20)
            }
        }
        .frame(width: Theme.cardWidth, height: height)
        .accessibilityHidden(true)
    }
}

/// The grid of the preview: fifteen squares across, centred, without a line stuck to the edge.
struct PlateGrid: View {
    var body: some View { Lines().stroke(.white.opacity(0.07), lineWidth: 1) }

    private struct Lines: Shape {
        func path(in rect: CGRect) -> Path {
            let step = rect.width / 15
            return Path { p in
                for i in -8...8 {
                    let x = rect.width / 2 + (CGFloat(i) + 0.5) * step, y = rect.height / 2 + CGFloat(i) * step
                    if x > 4, x < rect.width - 4 { p.move(to: CGPoint(x: x, y: 0)); p.addLine(to: CGPoint(x: x, y: rect.height)) }
                    if y > 4, y < rect.height - 4 { p.move(to: CGPoint(x: 0, y: y)); p.addLine(to: CGPoint(x: rect.width, y: y)) }
                }
            }
        }
    }
}

/// The name of the part, and under it the one of the plate when the file gives one.
struct NamePill: View {
    let name: String
    var plate: String?

    var body: some View {
        VStack(alignment: .leading, spacing: -1) {
            Text(name).style(.body)
            if let plate { Text(plate).style(.smallRegular).foregroundStyle(Theme.secondary) }
        }
        .lineLimit(1)
        .padding(.horizontal, 12)
        .frame(height: plate == nil ? 28 : 42)
        .pill(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityElement(children: .combine)
        .help(Text(verbatim: [name, plate].compactMap { $0 }.joined(separator: "\n")))   // whole, even when cut on screen
    }
}

extension PanelState {
    /// Nil if the printer gives no name: no empty pill.
    var namePill: NamePill? { isPrint ? report.jobName.map { NamePill(name: $0, plate: plateName) } : nil }
}

/// The name pill in its place, on the preview, the video or the drawing. It stops before the part.
struct PieceName: View {
    let pill: NamePill
    /// Nil: no part to avoid.
    let image: FileImage?
    var widest = CGFloat(PiecePlacement.nameWidest)
    /// How many round buttons, at the top right.
    let buttons: Int
    let height: CGFloat

    var body: some View {
        PieceLayout(image: image, widest: widest, buttons: buttons) { pill }.frame(width: Theme.cardWidth, height: height)
    }
}

private struct IsPiece: LayoutValueKey { static let defaultValue = false }

/// Measures the name as it is displayed, then places the part and the name. Worked out again only if the image, the name, the buttons or the height change.
private struct PieceLayout: Layout {
    let image: FileImage?
    var widest = CGFloat(PiecePlacement.nameWidest)
    let buttons: Int

    struct Cache {
        var image: FileImage?, size = CGSize.zero, name: CGSize?, buttons = 0
        var place: PiecePlacement?
    }

    func makeCache(subviews: Subviews) -> Cache { Cache() }
    func updateCache(_ cache: inout Cache, subviews: Subviews) {}
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) -> CGSize { proposal.replacingUnspecifiedDimensions() }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) {
        let pill = subviews.first { !$0[IsPiece.self] }, name = pill?.sizeThatFits(.unspecified)
        if cache.place == nil || cache.image != image || cache.size != bounds.size || cache.name != name || cache.buttons != buttons {
            let place = (image?.silhouette).map { PiecePlacement($0, in: bounds.size, name: name, buttons: buttons) }
            cache = Cache(image: image, size: bounds.size, name: name, buttons: buttons, place: place)
        }
        if let piece = subviews.first(where: { $0[IsPiece.self] }), let frame = cache.place?.frame {
            piece.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: ProposedViewSize(frame.size))
        }
        if let name {
            let width = min(name.width, widest, cache.place.map { CGFloat($0.nameWidth) } ?? .infinity)
            pill?.place(at: CGPoint(x: bounds.minX + 8, y: bounds.minY + 8), proposal: ProposedViewSize(width: width, height: nil))
        }
    }
}

/// The part and its shadow, at the given size.
private struct PieceView: View {
    let image: FileImage

    var body: some View {
        GeometryReader { place in
            let picture = Image(decorative: image.image, scale: 2).resizable().interpolation(.high).antialiased(true)
            let k = min(1.2, max(place.size.width, place.size.height) / 94)   // the shadow softens a little with the size
            picture.renderingMode(.template).foregroundStyle(.black.opacity(0.42)).blur(radius: 2.6 * k).offset(x: 1.5, y: 3.6)
            picture
        }
    }
}

/// The image of the file on a small square plate, for thumbnails.
struct FilePlate: View {
    let image: FileImage
    let size: CGFloat

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 5, style: .continuous)
        ZStack {
            shape.fill(image.needsDarkPlate ? Theme.darkPlate : Theme.plate)
            let picture = Image(decorative: image.image, scale: 2).resizable().interpolation(.high).antialiased(true)
            if image.isCutOut {
                let k = size / 120   // the shadow follows the size of the plate
                picture.renderingMode(.template).scaledToFit().foregroundStyle(.black.opacity(0.42)).frame(width: size * 0.78, height: size * 0.78)
                    .blur(radius: 2.6 * k).offset(x: 1.5 * k, y: 3.6 * k)
                picture.scaledToFit().frame(width: size * 0.78, height: size * 0.78)
            } else {
                picture.scaledToFill().frame(width: size, height: size)
            }
        }
        .frame(width: size, height: size)
        .clipShape(shape)
        .overlay { shape.strokeBorder(.white.opacity(0.16), lineWidth: 1) }
        .accessibilityHidden(true)
    }
}

/// The thumbnail of a past print. Without an image, a ring in the colour of the filament: 26 out of 46, 20 out of 36.
struct JobThumbnail: View {
    let job: JobRecord
    let image: FileImage?
    var size: CGFloat = 46

    var body: some View {
        if let image {
            FilePlate(image: image, size: size)
        } else {
            let shape = RoundedRectangle(cornerRadius: 5, style: .continuous)
            let ring = (size * 26 / 46).rounded(), k = ring / 26
            let paint = job.filaments.last.flatMap { FilamentPaint(hex: $0.colorHex, isTransparent: $0.isTransparent == true) }
            ZStack {
                shape.fill(Theme.background)
                shape.strokeBorder(Theme.line, lineWidth: 1)
                Circle().inset(by: 4 * k).stroke(paint?.color ?? Theme.disabled, lineWidth: 8 * k).frame(width: ring, height: ring)
                if paint?.needsOutline == true {
                    Circle().strokeBorder(Theme.disabled, lineWidth: 1).frame(width: ring + 1, height: ring + 1)
                    Circle().strokeBorder(Theme.disabled, lineWidth: 1).frame(width: 10 * k, height: 10 * k)
                }
            }
            .frame(width: size, height: size)
            .accessibilityHidden(true)
        }
    }
}
