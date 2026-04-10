//
//  NavigationTool.swift
//  AIAgentTestbed
//
//  Created by Preet Singh on 2026-03-01.
//

import Foundation

/// Navigates to a tab or screen inside AIAgentTestbed.
///
/// This is the tool Claude uses to fulfil navigation intents like
/// "go to the list" or "show me the settings screen".
///
/// No consent required — the tool operates entirely within the app itself,
/// not accessing any external data or device resources.
struct NavigationTool: AgentTool {

    let name        = "navigate"
    let description = "Navigate to a screen in the AIAgentTestbed app. Supported targets: home, list, settings, detail (requires item_name), filter (requires keyword), alert (requires message)."
    let requiredConsent: ToolCategory? = nil  // own app — no user consent needed

    var inputSchema: ToolInputSchema {
        ToolInputSchema(
            properties: [
                "target": ToolProperty(
                    type: "string",
                    description: "One of: home | list | settings | detail | filter | alert"
                ),
                "param": ToolProperty(
                    type: "string",
                    description: "Required for 'detail' (item name), 'filter' (search keyword), or 'alert' (message text). Omit for home / list / settings."
                )
            ],
            required: ["target"]
        )
    }

    func execute(inputJSON: String) async throws -> String {
        guard let data = inputJSON.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let target = json["target"] as? String else {
            return "Navigation error: missing required 'target' field."
        }

        let param = json["param"] as? String ?? ""

        let navigationTarget: NavigationTarget
        switch target {
        case "home":     navigationTarget = .home
        case "list":     navigationTarget = .list
        case "settings": navigationTarget = .settings
        case "detail":   navigationTarget = .detail(param.isEmpty ? "Unknown Item" : param)
        case "filter":   navigationTarget = .filter(param)
        case "alert":    navigationTarget = .showAlert(param.isEmpty ? "Alert from ReAct agent" : param)
        default:
            return "Navigation error: unknown target '\(target)'. Use home | list | settings | detail | filter | alert."
        }

        // AgentViewModel.shared is the bridge between engine-land and SwiftUI-land.
        // It's set at app launch in RootView.onAppear.
        await AgentViewModel.shared?.navigate(to: navigationTarget)
        return "Navigated to \(target)\(param.isEmpty ? "" : " (\(param))")"
    }
}
