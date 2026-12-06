import Flutter
import WebKit

@MainActor
final class TiebaWebSession {
  private static let homeURL = URL(string: "https://tieba.baidu.com/")!
  private static let tiebaHosts: Set<String> = [
    "tieba.baidu.com", "c.tieba.baidu.com", "tiebac.baidu.com",
  ]
  private let dataStore = WKWebsiteDataStore.default()
  private var pendingOperation: Task<Void, Never>?

  func register(with messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "frosted/cookies", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      let previous = self.pendingOperation
      self.pendingOperation = Task {
        await previous?.value
        await self.handle(call, result: result)
      }
    }
  }

  private func handle(_ call: FlutterMethodCall, result: FlutterResult) async {
    let arguments = call.arguments as? [String: Any]
    switch call.method {
    case "read":
      result(await cookies(for: Self.homeURL))
    case "readRaw":
      let rawURL = arguments?["url"] as? String ?? Self.homeURL.absoluteString
      guard let url = URL(string: rawURL) else {
        result("")
        return
      }
      let cookies = await cookies(for: url)
      let header = cookies.sorted { $0.key < $1.key }
        .map { "\($0.key)=\($0.value)" }
        .joined(separator: "; ")
      result(header)
    case "inject":
      if let cookies = arguments?["cookies"] as? [String: String] {
        await restore(cookies)
      }
      result(nil)
    case "clear":
      await clear()
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func cookies(for url: URL) async -> [String: String] {
    Self.matchingCookies(await dataStore.httpCookieStore.allCookies(), for: url)
  }

  static func matchingCookies(_ cookies: [HTTPCookie], for url: URL) -> [String: String] {
    guard url.scheme == "https", let host = url.host?.lowercased(), tiebaHosts.contains(host) else {
      return [:]
    }
    let encodedPath = URLComponents(url: url, resolvingAgainstBaseURL: false)?.percentEncodedPath
    let path = encodedPath.flatMap { $0.isEmpty ? nil : $0 } ?? "/"
    let now = Date()
    let applicable = cookies.filter { cookie in
      let domain = cookie.domain.lowercased()
      let isDomainCookie = domain.hasPrefix(".")
      let plainDomain = isDomainCookie ? String(domain.dropFirst()) : domain
      guard isBaiduDomain(plainDomain) else { return false }
      let domainMatches = host == plainDomain || (isDomainCookie && host.hasSuffix(domain))
      let cookiePath = cookie.path
      let pathPrefix = cookiePath.hasSuffix("/") ? cookiePath : cookiePath + "/"
      let pathMatches = path == cookiePath || path.hasPrefix(pathPrefix)
      return domainMatches && pathMatches && (cookie.expiresDate ?? .distantFuture) > now
        && !cookie.name.isEmpty && !cookie.value.isEmpty
    }.sorted { first, second in
      // 先写宽域，后写更具体的域名。同一域名下由 host-only 和更具体的路径覆盖。
      priority(for: first) < priority(for: second)
    }
    return Dictionary(applicable.map { ($0.name, $0.value) }, uniquingKeysWith: { _, newer in newer })
  }

  private static func priority(for cookie: HTTPCookie) -> (Int, Int, Int) {
    let domain = cookie.domain
    let isDomainCookie = domain.hasPrefix(".")
    return (isDomainCookie ? domain.count - 1 : domain.count, isDomainCookie ? 0 : 1, cookie.path.count)
  }

  private func restore(_ restored: [String: String]) async {
    guard let account = restored["BDUSS"], !account.isEmpty else { return }
    var current = await cookies(for: Self.homeURL)
    if current["BDUSS"] != account {
      await clear()
      current = [:]
    }
    for (name, value) in restored where current[name] != value {
      if let cookie = Self.restoredCookie(name: name, value: value) {
        await dataStore.httpCookieStore.setCookie(cookie)
      }
    }
  }

  static func restoredCookie(name: String, value: String) -> HTTPCookie? {
    let tokenCharacters = CharacterSet(charactersIn: "!#$%&'*+-.^_`|~0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ")
    guard !name.isEmpty, name.unicodeScalars.allSatisfy(tokenCharacters.contains),
      !value.isEmpty, value.utf8.allSatisfy({ (0x21...0x7E).contains($0) && ![0x22, 0x2C, 0x3B, 0x5C].contains($0) })
    else { return nil }
    return HTTPCookie.cookies(withResponseHeaderFields: [
      "Set-Cookie": "\(name)=\(value); Path=/; Secure; HttpOnly",
    ], for: homeURL).first
  }

  private func clear() async {
    let dataTypes = WKWebsiteDataStore.allWebsiteDataTypes()
    let records = await dataStore.dataRecords(ofTypes: dataTypes)
    let baiduRecords = records.filter { Self.isBaiduDomain($0.displayName.lowercased()) }
    await dataStore.removeData(ofTypes: dataTypes, for: baiduRecords)
  }

  private static func isBaiduDomain(_ domain: String) -> Bool {
    domain == "baidu.com" || domain.hasSuffix(".baidu.com")
  }
}
