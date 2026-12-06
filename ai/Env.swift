//
//  Env.swift
//  ai
//

import Foundation

/// Minimal `.env` reader. Lookup order:
/// 1. `.env` copied into the app bundle's resources
/// 2. `.env` next to the `.app` / inside `Contents/`
/// 3. repo root `.env` (Debug only, resolved from `#filePath`)
/// 4. real process environment
enum Env {
    static var webURL: URL? {
        guard let raw = value("WEB_URL"), let url = URL(string: raw) else { return nil }
        return url
    }

    static func value(_ key: String) -> String? {
        values[key] ?? ProcessInfo.processInfo.environment[key]
    }

    private static let values: [String: String] = {
        for file in candidateFiles() {
            if let text = try? String(contentsOf: file, encoding: .utf8) {
                return parse(text)
            }
        }
        return [:]
    }()

    private static func candidateFiles() -> [URL] {
        var urls: [URL] = []

        if let bundled = Bundle.main.url(forResource: ".env", withExtension: nil) {
            urls.append(bundled)
        }

        urls.append(Bundle.main.bundleURL.appendingPathComponent(".env"))
        urls.append(Bundle.main.bundleURL.deletingLastPathComponent().appendingPathComponent(".env"))

        #if DEBUG
        // #filePath = <repo>/ai/Env.swift -> <repo>/.env
        let repoRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        urls.append(repoRoot.appendingPathComponent(".env"))
        #endif

        return urls
    }

    private static func parse(_ text: String) -> [String: String] {
        var result: [String: String] = [:]

        for rawLine in text.split(whereSeparator: \.isNewline) {
            var line = rawLine.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty, !line.hasPrefix("#") else { continue }
            if line.hasPrefix("export ") {
                line.removeFirst("export ".count)
            }
            guard let separator = line.firstIndex(of: "=") else { continue }

            let key = line[line.startIndex..<separator].trimmingCharacters(in: .whitespaces)
            var value = line[line.index(after: separator)...].trimmingCharacters(in: .whitespaces)

            if value.count >= 2 {
                let quoted = (value.hasPrefix("\"") && value.hasSuffix("\""))
                    || (value.hasPrefix("'") && value.hasSuffix("'"))
                if quoted {
                    value = String(value.dropFirst().dropLast())
                }
            }

            guard !key.isEmpty, !value.isEmpty else { continue }
            result[key] = value
        }

        return result
    }
}
