//
//  WebFetchTool.swift
//  AIAgentTestbed
//
//  Created by Preet Singh on 2026-03-01.
//

import Foundation

/// Fetches the text content of any public URL via URLSession.
///
/// Returns the first 2 000 characters of the response body so Claude can read
/// headlines, prices, or short documents without overwhelming the context window.
///
/// Consent required: `.webFetch` — the user must explicitly allow the agent to
/// make outbound HTTP requests before this tool can run.
struct WebFetchTool: AgentTool {

    let name        = "web_fetch"
    let description = "Fetch the text content of any public URL. Returns up to 2 000 characters of the response body. Use this to look up live data: prices, news, weather, or any publicly accessible page."
    let requiredConsent: ToolCategory? = .webFetch

    var inputSchema: ToolInputSchema {
        ToolInputSchema(
            properties: [
                "url": ToolProperty(
                    type: "string",
                    description: "The full URL to fetch, including scheme (https://...)."
                )
            ],
            required: ["url"]
        )
    }

    func execute(inputJSON: String) async throws -> String {
        guard let data = inputJSON.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let urlString = json["url"] as? String,
              let url = URL(string: urlString) else {
            return "Error: invalid or missing 'url' in tool input."
        }

        let (responseData, response) = try await URLSession.shared.data(from: url)

        guard let httpResponse = response as? HTTPURLResponse else {
            return "Error: received a non-HTTP response."
        }
        guard (200..<300).contains(httpResponse.statusCode) else {
            return "Error: HTTP \(httpResponse.statusCode) from \(urlString)."
        }

        let text = String(data: responseData, encoding: .utf8)
                ?? String(data: responseData, encoding: .isoLatin1)
                ?? "(binary response — not text)"

        // Cap the result so we don't flood Claude's context window.
        let truncated = String(text.prefix(2_000))
        return truncated.isEmpty ? "(empty response body)" : truncated
    }
}
