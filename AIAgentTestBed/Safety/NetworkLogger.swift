//
//  NetworkLogger.swift
//  AIAgentTestbed
//
//  Created by Preet Singh on 2026-03-01.
//

import Foundation
import Observation

// MARK: - NetworkLogEntry

/// A metadata-only snapshot of one outbound API request/response cycle.
///
/// **Privacy guarantee:** No request or response body content is ever stored here.
/// Logging body content would be a privacy violation — we already ask the user
/// to consent to PII scanning *before* sending. Body sizes are captured as byte counts
/// so the user can see how much data was sent/received without exposing what it was.
///
/// URL is logged as host + path only (e.g. `api.anthropic.com/v1/messages`).
/// Query strings and Authorization headers are intentionally omitted.
struct NetworkLogEntry: Identifiable, Sendable {
    let id: UUID
    let timestamp: Date
    let method: String          // "GET" or "POST"
    let host: String            // e.g. "api.anthropic.com"
    let path: String            // e.g. "/v1/messages"
    let requestBodyBytes: Int   // encoded request size in bytes
    let responseBodyBytes: Int  // decoded response size in bytes
    let statusCode: Int         // HTTP status (200, 400, 500, etc.)
    let latencyMs: Int          // round-trip time in milliseconds
    let engineName: String      // which engine made this call

    /// Display-friendly URL combining host + path.
    var displayURL: String { "\(host)\(path)" }

    /// True when the call succeeded at the HTTP level.
    var isSuccess: Bool { (200..<300).contains(statusCode) }
}

// MARK: - NetworkLogger

/// Collects metadata about outbound API requests for the Network Transparency inspector.
///
/// Accessed as `NetworkLogger.shared` by engines (ClaudeAPIEngine, ReActEngine) that
/// live outside SwiftUI and cannot receive environment values.
/// Views read `NetworkLogger.shared` via `@Environment` injection from `AIAgentTestbedApp`.
///
/// Entries accumulate until the user taps "Clear" in NetworkTransparencyView,
/// or until `PrivacyManager.isNetworkInspectorEnabled` is turned off (capture stops,
/// existing entries stay visible until cleared).
@MainActor
@Observable
final class NetworkLogger {

    // MARK: - Singleton

    /// Set at app launch so engines can log without a SwiftUI environment reference.
    /// Pattern mirrors AgentViewModel.shared used for App Intents.
    static var shared: NetworkLogger?

    // MARK: - State

    /// All captured entries, newest first.
    private(set) var entries: [NetworkLogEntry] = []

    /// When false, `log(_:)` is a no-op — no new entries are captured.
    /// Mirrors `PrivacyManager.isNetworkInspectorEnabled` (the engine reads the
    /// singleton flag directly, avoiding a separate environment lookup).
    var isEnabled: Bool = false

    // MARK: - Mutations

    /// Records one request/response cycle. No-op if `isEnabled` is false.
    /// Engines call this immediately after receiving an HTTP response,
    /// before they parse or process the body.
    func log(_ entry: NetworkLogEntry) {
        guard isEnabled else { return }
        entries.insert(entry, at: 0)  // newest first, matching the activity log convention
    }

    /// Removes all entries. Called from the clear button in NetworkTransparencyView.
    func clear() {
        entries.removeAll()
    }
}
