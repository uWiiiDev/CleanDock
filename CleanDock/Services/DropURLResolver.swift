import AppKit
import Foundation
import UniformTypeIdentifiers

/// Reliably extracts local file URLs from `NSItemProvider` items dragged from Finder or other apps.
enum DropURLResolver {
    static func extractFileURLs(
        from providers: [NSItemProvider],
        completion: @escaping @MainActor ([URL]) -> Void
    ) {
        let matchingProviders = providers.filter {
            $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier)
        }

        guard !matchingProviders.isEmpty else {
            Task { @MainActor in completion([]) }
            return
        }

        let lock = NSLock()
        var results: [(Int, URL)] = []
        let group = DispatchGroup()

        for (index, provider) in matchingProviders.enumerated() {
            group.enter()
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                defer { group.leave() }
                guard let url = decodeURL(from: item), url.isFileURL else { return }
                lock.lock()
                results.append((index, url))
                lock.unlock()
            }
        }

        group.notify(queue: .main) {
            let ordered = results
                .sorted { $0.0 < $1.0 }
                .map { $0.1 }

            var seen: Set<String> = []
            var unique: [URL] = []
            for url in ordered {
                let key = url.standardizedFileURL.path
                if seen.insert(key).inserted {
                    unique.append(url)
                }
            }

            Task { @MainActor in
                completion(unique)
            }
        }
    }

    private static func decodeURL(from item: NSSecureCoding?) -> URL? {
        if let url = item as? URL {
            return url
        }
        if let nsurl = item as? NSURL {
            return nsurl as URL
        }
        if let data = item as? Data {
            if let url = URL(dataRepresentation: data, relativeTo: nil) {
                return url
            }
            if let str = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) {
                return URL(string: str) ?? URL(fileURLWithPath: str)
            }
        }
        if let str = item as? String {
            let trimmed = str.trimmingCharacters(in: .whitespacesAndNewlines)
            return URL(string: trimmed) ?? URL(fileURLWithPath: trimmed)
        }
        return nil
    }
}
