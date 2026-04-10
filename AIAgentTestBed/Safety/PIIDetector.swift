// PIIDetector.swift
// AIAgentTestbed
// Created by Preet Singh on 2026-03-01
//
// Scans text for common categories of Personally Identifiable Information (PII)
// before a command is sent to a cloud AI engine.
//
// Design decisions:
//   - Sendable struct: no mutable state, safe to call from any concurrent context
//   - Static NSRegularExpression cache: regex compilation is expensive (builds a DFA);
//     compiling once at load time means scan() only does fast O(n) matching
//   - Redaction: shows enough of the match for the user to recognise what was detected
//     without fully revealing the secret in a UI widget
//   - Client-side only: this scanner runs on the device before any network call.
//     It doesn't send patterns to a server or use any external service.

import Foundation

// MARK: - PIIDetection

/// A single PII match found by PIIDetector.scan(_:).
struct PIIDetection: Identifiable, Sendable {

    /// The category of personal data detected.
    enum PIIType: String, Sendable {
        case email      = "email address"
        case phone      = "phone number"
        case ssn        = "Social Security Number"
        case creditCard = "credit card number"
        case ipAddress  = "IP address"
    }

    let id    = UUID()
    let type  : PIIType

    /// A partially masked version of the matched text, safe to display in the warning banner.
    /// Example: "jo**@ex****.com" — identifiable but not fully exposed.
    let redacted: String
}

// MARK: - PIIWarning

/// Produced when scan() finds PII in a command that's about to be sent to a cloud engine.
/// Stored in AgentViewModel.pendingPIIWarning and displayed as a banner in AgentConsoleView.
struct PIIWarning: Identifiable, Sendable {
    let id       = UUID()
    let command  : String           // the original command text, preserved for re-send
    let findings : [PIIDetection]

    /// Human-readable summary line for the warning banner.
    var displaySummary: String {
        // Deduplicate by type (same email appearing twice = one mention)
        let uniqueTypes = Set(findings.map { $0.type.rawValue }).sorted()
        switch uniqueTypes.count {
        case 0:  return "Potential personal data detected."
        case 1:  return "Your command appears to contain a \(uniqueTypes[0])."
        default:
            let list = uniqueTypes.dropLast().joined(separator: ", ")
            return "Your command appears to contain a \(list) and a \(uniqueTypes.last!)."
        }
    }

    /// Short labels of the first 3 redacted matches, shown as pills in the banner.
    var redactedPreviews: [String] {
        Array(findings.prefix(3).map { $0.redacted })
    }
}

// MARK: - PIIDetector

/// Scans a string for common PII patterns using pre-compiled NSRegularExpression objects.
///
/// Usage:
///   let findings = PIIDetector().scan("email me at john@example.com")
///   // findings[0].type == .email, findings[0].redacted == "jo**@ex****.com"
///
/// Thread safety: @unchecked Sendable.
///   NSRegularExpression is documented as thread-safe for concurrent use after initialization.
///   Our regex objects are stored in a static constant — immutable after first access.
struct PIIDetector: @unchecked Sendable {

    // MARK: - Compiled Patterns (static — compiled once, reused forever)

    private static let patterns: [(PIIDetection.PIIType, NSRegularExpression)] = {
        //
        // Each raw string uses Swift's #"..."# syntax which treats backslashes literally,
        // avoiding the need to double-escape every \d, \b, etc.
        //
        let entries: [(PIIDetection.PIIType, String)] = [

            // Email: RFC 5321-ish local part + @ + domain + TLD
            // Catches: user@domain.com, user.name+tag@sub.domain.org
            (.email,
             #"[A-Z0-9._%+\-]+@[A-Z0-9.\-]+\.[A-Z]{2,}"#),

            // US phone: optional country code, flexible separators
            // Catches: (555) 867-5309, 555.867.5309, +1-800-555-0100
            (.phone,
             #"(\+?1[-.\s]?)?\(?\d{3}\)?[-.\s]\d{3}[-.\s]\d{4}"#),

            // US Social Security Number: ddd-dd-dddd with word boundaries
            // Word boundaries (\b) prevent matching inside longer digit strings
            (.ssn,
             #"\b\d{3}-\d{2}-\d{4}\b"#),

            // Credit card: 16 digits in 4 groups, optional space/dash separators
            // Catches: 4111111111111111, 4111 1111 1111 1111, 4111-1111-1111-1111
            (.creditCard,
             #"\b\d{4}[\s\-]?\d{4}[\s\-]?\d{4}[\s\-]?\d{4}\b"#),

            // IPv4 address: each octet validated to 0-255 range
            // A simple \d{1,3}\.\d{1,3}\.\d{1,3}\.\d{1,3} would match "999.999.999.999"
            // This pattern validates each octet properly:
            //   25[0-5]     = 250-255
            //   2[0-4]\d    = 200-249
            //   [01]?\d\d?  = 0-199
            (.ipAddress,
             #"\b(?:(?:25[0-5]|2[0-4]\d|[01]?\d\d?)\.){3}(?:25[0-5]|2[0-4]\d|[01]?\d\d?)\b"#),
        ]

        // compactMap: if any regex fails to compile (shouldn't happen with literal patterns)
        // we skip it silently rather than crashing at app launch
        return entries.compactMap { type, pattern in
            guard let regex = try? NSRegularExpression(
                pattern: pattern,
                options: .caseInsensitive
            ) else {
                return nil
            }
            return (type, regex)
        }
    }()

    // MARK: - Scan

    /// Scans `text` for all supported PII categories.
    /// Returns an empty array if no PII is found — callers check `isEmpty` to decide
    /// whether to show a warning.
    ///
    /// - Complexity: O(patterns × n) where n is the character count of text.
    ///   For typical command inputs (< 500 chars) this is negligible.
    func scan(_ text: String) -> [PIIDetection] {
        let nsText  = text as NSString
        let range   = NSRange(location: 0, length: nsText.length)
        var results : [PIIDetection] = []

        for (type, regex) in Self.patterns {
            let matches = regex.matches(in: text, options: [], range: range)
            for match in matches {
                let matched = nsText.substring(with: match.range)
                results.append(PIIDetection(
                    type:     type,
                    redacted: redact(matched, type: type)
                ))
            }
        }

        return results
    }

    // MARK: - Redaction

    /// Produces a partially masked display string from a PII match.
    /// The strategy varies by type to preserve recognisability while hiding the bulk of the value.
    private func redact(_ value: String, type: PIIDetection.PIIType) -> String {
        switch type {

        case .email:
            // "john.doe@example.com"  →  "jo**@ex****.com"
            let parts = value.split(separator: "@", maxSplits: 1)
            guard parts.count == 2 else { return "***@***.***" }
            let local = String(parts[0])
            let domain = String(parts[1])

            let maskedLocal = String(local.prefix(2))
                            + String(repeating: "*", count: max(local.count - 2, 2))

            let domainParts = domain.split(separator: ".", maxSplits: 1)
            let maskedHost  = domainParts.isEmpty
                ? "****"
                : String(domainParts[0].prefix(2)) + String(repeating: "*", count: 4)
            let tld = domainParts.count > 1 ? ".\(domainParts[1])" : ""

            return "\(maskedLocal)@\(maskedHost)\(tld)"

        case .phone:
            // "+1 (555) 867-5309"  →  "***-***-5309"
            let digits = value.filter { $0.isNumber }
            let last4  = digits.count >= 4 ? String(digits.suffix(4)) : digits
            return "***-***-\(last4)"

        case .ssn:
            // "123-45-6789"  →  "***-**-6789"
            let digits = value.filter { $0.isNumber }
            let last4  = digits.count >= 4 ? String(digits.suffix(4)) : digits
            return "***-**-\(last4)"

        case .creditCard:
            // "4111 1111 1111 1234"  →  "**** **** **** 1234"
            let digits = value.filter { $0.isNumber }
            let last4  = digits.count >= 4 ? String(digits.suffix(4)) : digits
            return "**** **** **** \(last4)"

        case .ipAddress:
            // "192.168.1.100"  →  "192.***.***.**"
            let parts = value.split(separator: ".")
            guard parts.count == 4 else { return "***.***.***.***" }
            return "\(parts[0]).***.***.***"
        }
    }
}
