//
//  AuthSettingsView.swift
//  TokenWatch
//
//  The Accounts tab: the list of providers, and the page of the one that was opened.
//

import SwiftUI

struct AuthSettingsView: View {
    @State private var page: ProviderPage?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    #if DEBUG
    /// The page last shown in the dev window, so a relaunch lands on the one being worked on
    private static let pageKey = "dev.providerPage"

    init() {
        guard DevSettingsWindow.isEnabled else { return }
        let last = UserDefaults.standard.string(forKey: Self.pageKey)
        _page = State(initialValue: ProviderPage.all.first { $0.id == last })
    }
    #endif

    var body: some View {
        ZStack {
            if let page {
                scroll { ProviderDetail(provider: page) { open(nil) } }
                    .transition(slide(from: .trailing))
            } else {
                scroll { ProviderList { open($0) } }
                    .transition(slide(from: .leading))
            }
        }
        .clipped()
    }

    private func scroll(@ViewBuilder _ content: () -> some View) -> some View {
        ScrollView {
            content()
                .settingColumn()
                .padding()
        }
    }

    /// The list lives on the left and the pages on the right, so both directions follow from that
    private func slide(from edge: Edge) -> AnyTransition {
        reduceMotion ? .opacity : .move(edge: edge).combined(with: .opacity)
    }

    private func open(_ next: ProviderPage?) {
        withAnimation(.easeInOut(duration: 0.22)) { page = next }
        #if DEBUG
        if DevSettingsWindow.isEnabled { UserDefaults.standard.set(next?.id, forKey: Self.pageKey) }
        #endif
    }
}
