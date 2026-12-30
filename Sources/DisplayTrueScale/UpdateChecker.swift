import Foundation

struct AvailableUpdate: Equatable {
    let version: String
    let page: URL
}

enum UpdateCheckError: Error {
    case unexpectedResponse
}

enum UpdateChecker {
    static let repository = "etnikbeqiri1/DisplayTrueScale"

    static var currentVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    }

    private struct Release: Decodable {
        let tagName: String
        let htmlURL: URL

        enum CodingKeys: String, CodingKey {
            case tagName = "tag_name"
            case htmlURL = "html_url"
        }
    }

    private static let notFound = 404

    static func fetchAvailableUpdate(completion: @escaping (Result<AvailableUpdate?, Error>) -> Void) {
        guard let url = URL(string: "https://api.github.com/repos/\(repository)/releases/latest") else {
            completion(.failure(UpdateCheckError.unexpectedResponse))
            return
        }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("DisplayTrueScale", forHTTPHeaderField: "User-Agent")
        URLSession.shared.dataTask(with: request) { data, response, error in
            if let error {
                completion(.failure(error))
                return
            }
            guard let status = (response as? HTTPURLResponse)?.statusCode else {
                completion(.failure(UpdateCheckError.unexpectedResponse))
                return
            }
            if status == notFound {
                completion(.success(nil))
                return
            }
            guard status == 200, let data, let release = try? JSONDecoder().decode(Release.self, from: data) else {
                completion(.failure(UpdateCheckError.unexpectedResponse))
                return
            }
            let version = release.tagName.trimmingCharacters(in: CharacterSet(charactersIn: "vV"))
            let update = isNewer(version, than: currentVersion) ? AvailableUpdate(version: version, page: release.htmlURL) : nil
            completion(.success(update))
        }.resume()
    }

    static func isNewer(_ candidate: String, than current: String) -> Bool {
        let parts = { (version: String) in version.split(separator: ".").map { Int($0.prefix { $0.isNumber }) ?? 0 } }
        let left = parts(candidate)
        let right = parts(current)
        for index in 0..<max(left.count, right.count) {
            let a = index < left.count ? left[index] : 0
            let b = index < right.count ? right[index] : 0
            if a != b { return a > b }
        }
        return false
    }
}
