//
//  UsageProvider.swift
//  TokenWatch
//

import Foundation

protocol UsageProvider: AnyObject {
    var providerType: ProviderType { get }
    func cancelAllRequests()
}
