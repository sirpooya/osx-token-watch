//
//  APIBillingCard.swift
//  TokenWatch
//

import AppKit
import SwiftUI

/// Pay as you go spend from console.anthropic.com, as one card at the bottom of the Account tab.
///
/// Optional and separate from the subscription, so until it is connected it is a single row. The
/// console has no browser login for apps, only its session key, so Connect opens a paste field.
struct APIBillingCard: View {
    @ObservedObject private var console = ConsoleAPIService.shared

    @State private var isConnecting = false
    @State private var sessionKey = ""
    /// Filled only when the key sees several organizations, so one has to be picked
    @State private var organizations: [ConsoleOrganization] = []
    @State private var isValidating = false
    @State private var errorMessage: String?

    var body: some View {
        AccountCard {
            if console.isConfigured {
                connected
            } else {
                notConnected
            }
        }
        .onAppear {
            if console.isConfigured { Task { await console.refresh() } }
        }
    }

    // MARK: - Connected

    @ViewBuilder
    private var connected: some View {
        AccountRow(
            name: L.History.apiBilling,
            plan: console.credentials.organizationName,
            onLogOut: { console.remove() }
        )

        if console.currentSpend != nil || console.prepaidCredits != nil {
            SettingSectionDivider()
        }
        if let spend = console.currentSpend {
            figure(L.APIConsole.currentSpend, spend.dollars, currency: nil)
        }
        if let credits = console.prepaidCredits {
            figure(L.APIConsole.prepaidCredits, credits.dollars, currency: credits.currency)
        }
        if let error = console.lastError {
            CredentialInlineError(message: error)
        }
    }

    private func figure(_ label: String, _ amount: Double, currency: String?) -> some View {
        HStack {
            Text(label).foregroundColor(.secondary)
            Spacer()
            Text(amount, format: .currency(code: currency ?? "USD"))
        }
        .font(.system(size: 12))
    }

    // MARK: - Not connected

    @ViewBuilder
    private var notConnected: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(L.History.apiBilling)
                    .font(.system(size: 13))
                Text(L.APIConsole.rowHint)
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 8)

            CredentialSecondaryButton(title: isConnecting ? L.Account.cancel : L.APIConsole.connect) {
                isConnecting.toggle()
                reset()
            }
        }

        if isConnecting {
            HStack(spacing: 8) {
                SecureField("sk-ant-...", text: $sessionKey)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 12, design: .monospaced))
                    .onSubmit(validate)

                CredentialSecondaryButton(title: L.APIConsole.connect, action: validate)
                    .disabled(trimmedKey.isEmpty || isValidating)
            }

            if organizations.isEmpty {
                Text(L.APIConsole.manualKeyHint)
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                Button(L.APIConsole.openConsole) {
                    NSWorkspace.shared.open(URL(string: "https://console.anthropic.com/settings/billing")!)
                }
                .buttonStyle(.link)
                .font(.system(size: 11))
            } else {
                Text(L.APIConsole.selectOrgHint)
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                ForEach(organizations) { organization in
                    CredentialSecondaryButton(title: organization.name) { connect(organization) }
                }
            }

            if let errorMessage { CredentialInlineError(message: errorMessage) }
        }
    }

    // MARK: - Actions

    private var trimmedKey: String {
        sessionKey.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// One organization connects straight away, several ask which.
    private func validate() {
        guard !trimmedKey.isEmpty, !isValidating else { return }
        isValidating = true
        errorMessage = nil
        organizations = []

        Task {
            defer { isValidating = false }
            do {
                let fetched = try await console.fetchOrganizations(sessionKey: trimmedKey)
                switch fetched.count {
                case 0: errorMessage = L.APIConsole.errorNoOrganizations
                case 1: connect(fetched[0])
                default: organizations = fetched
                }
            } catch {
                errorMessage = L.APIConsole.errorInvalidKey
            }
        }
    }

    private func connect(_ organization: ConsoleOrganization) {
        let key = trimmedKey
        isConnecting = false
        reset()
        Task { await console.save(sessionKey: key, organization: organization) }
    }

    private func reset() {
        sessionKey = ""
        organizations = []
        errorMessage = nil
    }
}
