import Foundation
import OpenFlowCore

struct UpdateInfo: Equatable {
    let versionTag: String
    let releaseURL: URL
}

enum UpdateCheckState: Equatable {
    case idle
    case checking
    case upToDate
    case available(UpdateInfo)
    case failed
}

@MainActor
final class UpdateChecker {
    private let latestReleaseURL = URL(string: "https://api.github.com/repos/ademaskan/OpenFlowBar/releases/latest")!

    var currentVersionString: String {
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "1.1.0"
    }

    func checkForUpdate() async -> UpdateCheckState {
        var request = URLRequest(url: latestReleaseURL)
        request.timeoutInterval = 8
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("OpenFlowBar/\(currentVersionString)", forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                return .failed
            }
            guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let tagName = json["tag_name"] as? String,
                  let htmlURLStr = json["html_url"] as? String,
                  let htmlURL = URL(string: htmlURLStr),
                  let latest = SemanticVersion(tag: tagName),
                  let current = SemanticVersion(tag: currentVersionString) else {
                return .failed
            }
            if latest > current {
                return .available(UpdateInfo(versionTag: tagName, releaseURL: htmlURL))
            }
            return .upToDate
        } catch {
            return .failed
        }
    }
}
