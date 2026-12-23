//
//  CredentialsChrome.swift
//  TokenWatch
//
//  Small pieces the account panes share: page title, bordered button, inline error.
//

import SwiftUI

// MARK: - Section header

struct CredentialSectionHeader<Trailing: View>: View {
    let title: String
    let icon: NSImage?
    @ViewBuilder let trailing: Trailing


    var body: some View {
        HStack(spacing: 6) {
            if let icon {
                Image(nsImage: icon)
                    .resizable()
                    .frame(width: 16, height: 16)
            }
            Text(title)
                .font(.system(size: 13, weight: .medium))
            Spacer(minLength: 8)
            trailing
        }
        .padding(.horizontal, 12)
    }
}

// MARK: - Buttons

/// The usual button in the Account tab: bordered and uncoloured
struct CredentialSecondaryButton: View {
    let title: String
    var systemImage: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: 11))
                }
                Text(title)
                    .font(.system(size: 12))
            }
            .padding(.horizontal, 2)
        }
        .buttonStyle(.bordered)
        .controlSize(.regular)
    }
}

/// Log Out: destructive, so red, but text alone until the pointer is on it, then a soft red capsule
struct DestructiveTextButton: View {
    let title: String
    let action: () -> Void

    @State private var isHovering = false

    private static let inset: CGFloat = 7

    var body: some View {
        Button(role: .destructive, action: action) {
            Text(title)
                .font(.system(size: 12))
                .foregroundColor(.red)
                .padding(.horizontal, Self.inset)
                .padding(.vertical, 4)
                .background(Capsule().fill(Color.red.opacity(isHovering ? 0.12 : 0)))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .animation(.easeOut(duration: 0.12), value: isHovering)
        // The text ends where the switches and ticks do, and the capsule keeps 5pt to the card's edge
        .padding(.trailing, -Self.inset)
        .padding(.vertical, -4)
    }
}

extension View {
    /// Capsule buttons for everything inside. Set once per window: the large sign in buttons are
    /// capsules on their own, and the smaller sizes next to them were rounded rectangles.
    @ViewBuilder
    func capsuleButtons() -> some View {
        if #available(macOS 14.0, *) { buttonBorderShape(.capsule) } else { self }
    }
}

/// The filled button for anything general: black, or white on a dark window. Orange and blue belong to Claude and
/// Codex, so only a button about one of them wears its colour.
struct MainButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.controlSize) private var controlSize

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundColor(Color(nsColor: .textBackgroundColor))
            .padding(.horizontal, 14)
            .frame(height: controlSize == .large ? 28 : 22)
            .background(Capsule().fill(Color(nsColor: .textColor).opacity(configuration.isPressed ? 0.75 : 1)))
            .opacity(isEnabled ? 1 : 0.35)
            .contentShape(Capsule())
    }
}

// MARK: - Bits and pieces

struct CredentialInlineError: View {
    let message: String

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 10))
                .foregroundColor(.orange)
            Text(message)
                .font(.system(size: 11))
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
