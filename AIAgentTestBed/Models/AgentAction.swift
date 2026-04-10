//
//  AgentAction.swift
//  AIAgentTestbed
//
//  Created by Preet Singh on 2026-03-01.
//

import Foundation

// MARK: - App Tab

/// The selectable tabs in the app, mirroring TabView selection values.
enum AppTab: String, CaseIterable, Hashable {
    case home     = "home"
    case list     = "list"
    case privacy  = "privacy"   // Step 10 — Privacy Dashboard (4th tab)
    case settings = "settings"
}

// MARK: - Navigation Target

/// All screens and overlay actions the agent can trigger.
enum NavigationTarget: Hashable, CustomStringConvertible {
    case home
    case list
    case detail(String)
    case settings
    case filter(String)
    case showAlert(String)

    var description: String {
        switch self {
        case .home:               return "Navigate to Home"
        case .list:               return "Navigate to List"
        case .detail(let name):   return "Open detail: \(name)"
        case .settings:           return "Navigate to Settings"
        case .filter(let kw):     return "Filter list by: \(kw)"
        case .showAlert(let msg): return "Show alert: \(msg)"
        }
    }

    /// The tab this target belongs to (nil for overlay-only actions).
    var tab: AppTab? {
        switch self {
        case .home:      return .home
        case .list:      return .list
        case .detail:    return .list   // Detail is pushed from List tab
        case .settings:  return .settings
        case .filter:    return .list
        case .showAlert: return nil
        }
    }
}

// MARK: - Agent Action

/// Parsed result returned by any `AgentEngine`.
enum AgentAction: CustomStringConvertible {
    /// Engine successfully parsed a navigation action.
    case navigate(NavigationTarget)
    /// Engine wants to surface informational text (no navigation).
    case showInfo(String)
    /// Engine could not confidently parse the command.
    case unknown(String)

    var description: String {
        switch self {
        case .navigate(let target): return target.description
        case .showInfo(let text):   return "Info: \(text)"
        case .unknown(let reason):  return "Unknown: \(reason)"
        }
    }

    /// Whether the action resolved to a concrete result.
    var isSuccess: Bool {
        switch self {
        case .navigate:  return true
        case .showInfo:  return true
        case .unknown:   return false
        }
    }
}
