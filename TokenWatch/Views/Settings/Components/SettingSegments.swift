//
//  SettingSegments.swift
//  TokenWatch
//

import SwiftUI

/// A capsule segmented control for a `SettingRow`: a soft track with a raised thumb that slides to
/// the selection.
///
/// The stock `.segmented` picker has square dividers and a solid accent block, which looked dated
/// next to the rest of the page. For two to four short, peer choices; longer lists use `SettingMenu`.
struct SettingSegments<Value: Hashable>: View {
    let options: [(value: Value, title: String)]
    @Binding var selection: Value
    /// Gets an orange dot: something there is waiting for the user
    var marked: Value?
    /// On both sides of a title
    var inset: CGFloat = 12

    @State private var frames: [Value: CGRect] = [:]
    @Environment(\.colorScheme) private var colorScheme

    private static var space: String { "SettingSegments" }
    /// Between the thumb and the edge of the track, the same on every side
    private static var edge: CGFloat { 3 }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(options, id: \.value) { option in
                segment(option.value, option.title)
            }
        }
        .coordinateSpace(name: Self.space)
        .onPreferenceChange(SegmentFrameKey<Value>.self) { frames = $0 }
        .padding(Self.edge)
        // One thumb that moves, behind all the segments. A thumb drawn inside each segment is a
        // different view every time, so it faded out and in instead of sliding.
        // It fills the same frame as the track and only its path is smaller. As a view of its own it was
        // rounded to the pixels separately and could sit half a point lower than the track.
        .background {
            if let frame = frames[selection] {
                SegmentThumb(x: frame.minX + Self.edge, width: frame.width, edge: Self.edge)
                    .fill(colorScheme == .dark ? Color.white.opacity(0.20) : .white)
                    .shadow(color: .black.opacity(0.14), radius: 1.5, y: 0.5)
                    .animation(.spring(response: 0.34, dampingFraction: 0.82), value: selection)
            }
        }
        // Round ends on both, not the default smooth ones: those are no longer parallel at two sizes, and
        // the edge around the thumb got thinner at the end than above it
        .background(Capsule(style: .circular).fill(Color.primary.opacity(0.07)))
        .fixedSize()
    }

    private func segment(_ value: Value, _ title: String) -> some View {
        let isSelected = selection == value

        return Button {
            selection = value
        } label: {
            // Colour only, no weight change: a heavier selected label would resize the segments
            HStack(spacing: 5) {
                Text(title)
                if marked == value { Circle().fill(Color.orange).frame(width: 6, height: 6) }
            }
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(isSelected ? .primary : .secondary)
                .animation(.easeOut(duration: 0.2), value: isSelected)
                .padding(.horizontal, inset)
                .frame(height: 20)
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .focusable(false)
        .background(
            GeometryReader { proxy in
                Color.clear.preference(
                    key: SegmentFrameKey<Value>.self,
                    value: [value: proxy.frame(in: .named(Self.space))]
                )
            }
        )
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// The thumb, drawn in the frame of the whole track
private struct SegmentThumb: Shape {
    var x: CGFloat
    var width: CGFloat
    let edge: CGFloat

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(x, width) }
        set { (x, width) = (newValue.first, newValue.second) }
    }

    func path(in rect: CGRect) -> Path {
        Capsule(style: .circular).path(in: CGRect(x: rect.minX + x, y: rect.minY + edge, width: width, height: rect.height - edge * 2))
    }
}

/// Where each segment sits, so the thumb can be placed under the selected one
private struct SegmentFrameKey<Value: Hashable>: PreferenceKey {
    static var defaultValue: [Value: CGRect] { [:] }

    static func reduce(value: inout [Value: CGRect], nextValue: () -> [Value: CGRect]) {
        value.merge(nextValue()) { $1 }
    }
}
