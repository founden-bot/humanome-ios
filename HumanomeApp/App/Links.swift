import Foundation

/// The site this app belongs to, and the pages of it the app opens.
enum Links {
    static let site = URL(string: "https://humanome.co")!
    static let terms = site.appending(path: "legal/terms")
    static let privacy = site.appending(path: "legal/privacy")
    static let support = site.appending(path: "contact")
    static let disclaimer = site.appending(path: "legal/disclaimer")
    static let forgot = site.appending(path: "forgot-password")
    static let email = "hello@humanome.co"

    static func page(_ path: String) -> URL { URL(string: path, relativeTo: site)!.absoluteURL }

    static func mail(subject: String, body: String = "") -> URL {
        var c = URLComponents()
        c.scheme = "mailto"
        c.path = email
        c.queryItems = [URLQueryItem(name: "subject", value: subject)] + (body.isEmpty ? [] : [URLQueryItem(name: "body", value: body)])
        return c.url!
    }
}

/// Calls to the site's own routes. It names itself, keeps the site's cookies (which hold the free questions, a sign-in
/// and an app purchase's access) and never sends anything the person did not ask it to.
enum Site {
    static let agent: String = {
        let v = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1"
        return "HumanomeApp/\(v) (iOS)"
    }()

    private static let session: URLSession = {
        let c = URLSessionConfiguration.default
        c.timeoutIntervalForRequest = 60
        c.httpCookieAcceptPolicy = .always
        c.httpShouldSetCookies = true
        c.httpAdditionalHeaders = ["User-Agent": agent, "Origin": "https://humanome.co", "Accept": "application/json"]
        return URLSession(configuration: c)
    }()

    static func send(_ method: String, _ path: String, body: [String: Any]? = nil) async throws -> (status: Int, data: Data) {
        var r = URLRequest(url: Links.page(path))
        r.httpMethod = method
        if let body {
            r.httpBody = try JSONSerialization.data(withJSONObject: body)
            r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        let (data, response) = try await session.data(for: r)
        return ((response as? HTTPURLResponse)?.statusCode ?? 0, data)
    }

    static func forgetCookies() {
        let store = HTTPCookieStorage.shared
        for c in store.cookies(for: Links.site) ?? [] where c.name.contains("session") { store.deleteCookie(c) }
    }
}
