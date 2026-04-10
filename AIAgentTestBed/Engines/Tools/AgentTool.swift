//
//  AgentTool.swift
//  AIAgentTestbed
//
//  Created by Preet Singh on 2026-03-01.
//

import Foundation

// MARK: - Tool Schema Types

/// A single property in a tool's JSON Schema definition.
/// These are sent to Claude so it knows how to format its `tool_use` calls.
struct ToolProperty: Encodable, Sendable {
    let type: String
    let description: String
}

/// The `input_schema` object Claude requires for each tool.
/// Always type "object" — Claude passes a flat JSON object as the tool input.
struct ToolInputSchema: Encodable, Sendable {
    let properties: [String: ToolProperty]
    let required: [String]

    // Encodes `type: "object"` as a constant field — no stored property needed.
    private enum CodingKeys: String, CodingKey {
        case type, properties, required
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode("object", forKey: .type)
        try container.encode(properties, forKey: .properties)
        try container.encode(required, forKey: .required)
    }
}

/// The full tool definition sent to the Claude API.
/// `input_schema` uses snake_case because that's what Anthropic's API expects.
struct ToolDefinition: Encodable, Sendable {
    let name: String
    let description: String
    let inputSchema: ToolInputSchema

    enum CodingKeys: String, CodingKey {
        case name, description
        case inputSchema = "input_schema"
    }
}

// MARK: - AgentTool Protocol

/// A concrete tool that a ReActEngine can invoke during its reasoning loop.
///
/// Conforming types are value types (structs) that can be safely passed across
/// concurrency boundaries — hence the `Sendable` requirement.
///
/// **Consent flow:**
///   Before calling `execute`, ReActEngine checks `consentManager.status(for: requiredConsent)`.
///   If `.notAsked` it throws `consentRequired` → ConsentGateView appears.
///   If `.denied` it throws `consentDenied` → shown as an informational error.
///   If `.granted` (or `requiredConsent == nil`) → `execute` is called immediately.
protocol AgentTool: Sendable {

    /// Name used by Claude to invoke this tool (must match `ToolDefinition.name`).
    var name: String { get }

    /// Plain-English description Claude uses to decide when to call this tool.
    var description: String { get }

    /// JSON Schema for the tool's input — tells Claude what parameters to supply.
    var inputSchema: ToolInputSchema { get }

    /// User-consent category this tool falls under.
    /// `nil` means no consent is required (e.g. NavigationTool operates on the app itself).
    var requiredConsent: ToolCategory? { get }

    /// Execute the tool with the JSON string Claude provided as input.
    /// Returns a plain-text result that is sent back to Claude as a `tool_result`.
    func execute(inputJSON: String) async throws -> String
}
