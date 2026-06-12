//
//  AIModelOption.swift
//  AIAgentTestbed
//
//  Created by Preet Singh on 2026-03-01.
//

import Foundation

/// The six AI backends the user can select.
enum AIModelOption: String, CaseIterable, Identifiable, Codable {
    case keyword          = "Keyword Matcher"
    case coreML           = "Core ML Classifier"
    case foundationModels = "Apple Intelligence"
    case gemmaOnDevice    = "Gemma 4 (on-device)"
    case claudeAPI        = "Claude API"
    case reactAgent       = "ReAct Agent"

    var id: String { rawValue }

    /// Short label used in the segmented control.
    var shortLabel: String {
        switch self {
        case .keyword:          return "K"
        case .coreML:           return "ML"
        case .foundationModels: return "AI"
        case .gemmaOnDevice:    return "Gemma"
        case .claudeAPI:        return "Claude"
        case .reactAgent:       return "ReAct"
        }
    }

    /// SF Symbol representing this backend.
    var systemImage: String {
        switch self {
        case .keyword:          return "textformat.abc"
        case .coreML:           return "cpu"
        case .foundationModels: return "brain.head.profile"
        case .gemmaOnDevice:    return "sparkles.rectangle.stack"
        case .claudeAPI:        return "network"
        case .reactAgent:       return "arrow.triangle.2.circlepath.circle"
        }
    }

    /// Whether this backend requires iOS 26+.
    var requiresiOS26: Bool {
        self == .foundationModels
    }

    /// Whether this backend needs the Claude API key to be configured.
    /// Both claudeAPI and reactAgent call the Anthropic Messages API.
    var requiresAPIKey: Bool {
        self == .claudeAPI || self == .reactAgent
    }

    /// Whether this backend sends data over the network.
    /// Used by PrivacyManager.isEngineBlocked(_:) to enforce Privacy Mode.
    /// Keyword, Core ML, Foundation Models, and Gemma all run entirely
    /// on-device; Claude API and ReAct make outbound calls to Anthropic.
    var requiresNetwork: Bool {
        self == .claudeAPI || self == .reactAgent
    }

    /// Human-readable label for where data is processed.
    /// Shown in the data-destination badge on AgentConsoleView results.
    var dataDestination: String {
        switch self {
        case .keyword:          return "On-Device"
        case .coreML:           return "On-Device"
        case .foundationModels: return "On-Device (Apple)"
        case .gemmaOnDevice:    return "On-Device (Gemma 4)"
        case .claudeAPI:        return "Anthropic"
        case .reactAgent:       return "Anthropic (multi-call)"
        }
    }

    /// Short privacy tier label used in ModelPickerView badges.
    var privacyBadgeLabel: String {
        switch self {
        case .keyword, .coreML: return "On-Device"
        case .foundationModels: return "Apple AI"
        case .gemmaOnDevice:    return "On-Device LLM"
        case .claudeAPI:        return "Cloud"
        case .reactAgent:       return "Cloud + Tools"
        }
    }

    /// One-line capability summary shown under the model name in ModelPickerView.
    var engineDescription: String {
        switch self {
        case .keyword:
            return "Regex & keyword rules. Instant, zero cost, works offline."
        case .coreML:
            return "Core ML text classifier stub. Swap in a .mlmodel to activate real inference."
        case .foundationModels:
            return "On-device LLM via Apple Intelligence (iOS 26+). Private by design."
        case .gemmaOnDevice:
            return "Gemma 4 E2B running locally via MediaPipe. Conversational, fully offline."
        case .claudeAPI:
            return "Single call to Claude Haiku via Anthropic API. Requires API key."
        case .reactAgent:
            return "ReAct loop: Claude reasons and calls tools. Multi-call, highest capability."
        }
    }
}
