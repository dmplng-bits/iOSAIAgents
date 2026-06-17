//
//  AIModelOption.swift
//  AIAgentTestbed
//
//  Created by Preet Singh on 2026-03-01.
//

import Foundation

/// The AI backends the user can select.
enum AIModelOption: String, CaseIterable, Identifiable, Codable {
    case keyword            = "Keyword Matcher"
    case coreML             = "Core ML Classifier"
    case foundationModels   = "Apple Intelligence"
    case privateCloudCompute = "Private Cloud Compute"
    case gemmaOnDevice      = "Gemma 4 (on-device)"
    case claudeAPI          = "Claude API"
    case reactAgent         = "ReAct Agent"

    var id: String { rawValue }

    /// Short label used in the segmented control.
    var shortLabel: String {
        switch self {
        case .keyword:            return "K"
        case .coreML:             return "ML"
        case .foundationModels:   return "AI"
        case .privateCloudCompute: return "PCC"
        case .gemmaOnDevice:      return "Gemma"
        case .claudeAPI:          return "Claude"
        case .reactAgent:         return "ReAct"
        }
    }

    /// SF Symbol representing this backend.
    var systemImage: String {
        switch self {
        case .keyword:            return "textformat.abc"
        case .coreML:             return "cpu"
        case .foundationModels:   return "brain.head.profile"
        case .privateCloudCompute: return "lock.icloud"
        case .gemmaOnDevice:      return "sparkles.rectangle.stack"
        case .claudeAPI:          return "network"
        case .reactAgent:         return "arrow.triangle.2.circlepath.circle"
        }
    }

    /// Whether this backend requires a recent iOS (26+ for the model APIs;
    /// Private Cloud Compute specifically needs the 26.4 SDK). Drives the
    /// "iOS 26+" badge in the model list.
    var requiresiOS26: Bool {
        self == .foundationModels || self == .privateCloudCompute
    }

    /// Whether this backend needs the Claude API key to be configured.
    /// Both claudeAPI and reactAgent call the Anthropic Messages API.
    /// Private Cloud Compute needs no key, auth, or account.
    var requiresAPIKey: Bool {
        self == .claudeAPI || self == .reactAgent
    }

    /// Whether this backend sends data off the device over the network.
    /// Used by PrivacyManager.isEngineBlocked(_:) to enforce Privacy Mode.
    /// Keyword, Core ML, Foundation Models, and Gemma run entirely on-device.
    /// Claude API and ReAct call Anthropic; Private Cloud Compute reaches Apple's
    /// attested, end-to-end private servers — still a network hop, so Privacy
    /// Mode (which promises nothing leaves the device) treats it as networked.
    var requiresNetwork: Bool {
        self == .claudeAPI || self == .reactAgent || self == .privateCloudCompute
    }

    /// Whether using this backend costs money. Only the Anthropic-billed engines
    /// do. Private Cloud Compute is free even though it uses the network, so its
    /// token counts are reported for transparency but never priced.
    var incursCloudCost: Bool {
        self == .claudeAPI || self == .reactAgent
    }

    /// Human-readable label for where data is processed.
    /// Shown in the data-destination badge on AgentConsoleView results.
    var dataDestination: String {
        switch self {
        case .keyword:            return "On-Device"
        case .coreML:             return "On-Device"
        case .foundationModels:   return "On-Device (Apple)"
        case .privateCloudCompute: return "Apple Private Cloud"
        case .gemmaOnDevice:      return "On-Device (Gemma 4)"
        case .claudeAPI:          return "Anthropic"
        case .reactAgent:         return "Anthropic (multi-call)"
        }
    }

    /// Short privacy tier label used in ModelPickerView badges.
    var privacyBadgeLabel: String {
        switch self {
        case .keyword, .coreML:   return "On-Device"
        case .foundationModels:   return "Apple AI"
        case .privateCloudCompute: return "Private Cloud"
        case .gemmaOnDevice:      return "On-Device LLM"
        case .claudeAPI:          return "Cloud"
        case .reactAgent:         return "Cloud + Tools"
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
        case .privateCloudCompute:
            return "Apple's server model over Private Cloud Compute. 32K context, no API key, free, end-to-end private."
        case .gemmaOnDevice:
            return "Gemma 4 E2B running locally via MediaPipe. Conversational, fully offline."
        case .claudeAPI:
            return "Single call to Claude Haiku via Anthropic API. Requires API key."
        case .reactAgent:
            return "ReAct loop: Claude reasons and calls tools. Multi-call, highest capability."
        }
    }
}
