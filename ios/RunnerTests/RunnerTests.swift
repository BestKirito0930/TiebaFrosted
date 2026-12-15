import Foundation
import Testing
@testable import Runner

@MainActor
struct RunnerTests {
  @Test
  func tiebaHostCookieWinsOverParentAndPassportCookies() throws {
    let url = try #require(URL(string: "https://tieba.baidu.com/"))
    let cookies = try [
      cookie("SESSION", "tieba", domain: "tieba.baidu.com"),
      cookie("SESSION", "tieba-domain", domain: ".tieba.baidu.com"),
      cookie("SESSION", "baidu", domain: ".baidu.com"),
      cookie("SESSION", "passport", domain: "wappass.baidu.com"),
      cookie("SHARED", "parent", domain: ".baidu.com"),
      cookie("UNRELATED", "other", domain: ".example.com"),
    ]

    #expect(TiebaWebSession.matchingCookies(cookies, for: url) == [
      "SESSION": "tieba", "SHARED": "parent",
    ])
  }

  @Test
  func readRespectsSchemeAndCookiePath() throws {
    let cookies = try [
      cookie("PATH", "root", domain: "tieba.baidu.com"),
      cookie("PATH", "specific", domain: "tieba.baidu.com", path: "/index/tbwise"),
      cookie("HOST_ONLY", "separate", domain: "baidu.com"),
    ]
    let page = try #require(URL(string: "https://tieba.baidu.com/index/tbwise/mine"))
    let sibling = try #require(URL(string: "https://tieba.baidu.com/index/tbwise-other"))
    let insecure = try #require(URL(string: "http://tieba.baidu.com/"))
    let external = try #require(URL(string: "https://tieba.baidu.com.example.com/"))

    #expect(TiebaWebSession.matchingCookies(cookies, for: page) == ["PATH": "specific"])
    #expect(TiebaWebSession.matchingCookies(cookies, for: sibling) == ["PATH": "root"])
    #expect(TiebaWebSession.matchingCookies(cookies, for: insecure).isEmpty)
    #expect(TiebaWebSession.matchingCookies(cookies, for: external).isEmpty)
  }

  @Test
  func restoredCookiesArePrivateToTheTiebaHost() throws {
    let restored = try #require(TiebaWebSession.restoredCookie(name: "SESSION", value: "fixture=="))
    #expect(restored.domain == "tieba.baidu.com")
    #expect(restored.isSecure && restored.isHTTPOnly && restored.isSessionOnly)
    #expect(TiebaWebSession.restoredCookie(name: "SESSION", value: "fixture; Domain=example.com") == nil)
  }

  @Test
  func nativeHttpSessionDisablesSharedCookieAndCacheStorage() {
    let config = TiebaNativeHttp.makeSessionConfiguration()
    #expect(!config.httpShouldSetCookies)
    #expect(config.httpCookieAcceptPolicy == .never)
    #expect(config.httpCookieStorage == nil)
    #expect(config.urlCache == nil)
    #expect(!config.waitsForConnectivity)
  }

  @Test
  func nativeHttpBuildRequestPreservesManualCookieAndDropsReservedHeaders() throws {
    let body = Data("k=v&sign=ABC".utf8)
    let request = try #require(
      TiebaNativeHttp.buildRequest(
        method: "post",
        urlString: "https://c.tieba.baidu.com/c/s/login",
        headers: [
          "cookie": "ka=open",
          "User-Agent": "bdtb for Android 11.10.8.6",
          "Content-Length": "9999",
          "Host": "c.tieba.baidu.com",
          "Connection": "keep-alive",
        ],
        body: body,
        timeoutMs: 20000
      )
    )

    #expect(request.httpMethod == "POST")
    #expect(!request.httpShouldHandleCookies)
    #expect(request.timeoutInterval == 20.0)
    #expect(request.value(forHTTPHeaderField: "cookie") == "ka=open")
    #expect(request.value(forHTTPHeaderField: "User-Agent") == "bdtb for Android 11.10.8.6")
    #expect(request.value(forHTTPHeaderField: "Content-Length") == nil)
    #expect(request.value(forHTTPHeaderField: "Host") == nil)
    #expect(request.value(forHTTPHeaderField: "Connection") == nil)
    #expect(request.httpBody == body)
    #expect(
      TiebaNativeHttp.buildRequest(
        method: "GET",
        urlString: "file:///etc/passwd",
        headers: nil,
        body: nil,
        timeoutMs: nil
      ) == nil
    )
  }

  @Test
  func nativeHttpNormalizeHeadersSplitsSetCookieAndReconcilesDecodedLength() throws {
    let url = try #require(URL(string: "https://c.tieba.baidu.com/c/s/login"))
    let response = try #require(
      HTTPURLResponse(
        url: url,
        statusCode: 200,
        httpVersion: "HTTP/1.1",
        headerFields: [
          "Content-Type": "application/json; charset=utf-8",
          "Content-Encoding": "gzip",
          "Content-Length": "42",
          "Set-Cookie":
            "FOO=bar; expires=Tue, 14-Dec-27 14:17:25 GMT; path=/, BAIDUID=abc:FG=1; expires=Tue, 14-Dec-27 14:17:25 GMT; path=/; domain=.baidu.com",
        ]
      )
    )

    let normalized = TiebaNativeHttp.normalizeHeaders(from: response, bodyLength: 137)
    #expect(normalized["content-type"] == ["application/json; charset=utf-8"])
    #expect(normalized["content-encoding"] == nil)
    #expect(normalized["content-length"] == ["137"])
    let cookies = Set(normalized["set-cookie"] ?? [])
    #expect(cookies.contains("FOO=bar"))
    #expect(cookies.contains("BAIDUID=abc:FG=1"))
  }

  @Test
  func nativeHttpMapsUrlErrorsToStructuredCodes() {
    #expect(TiebaNativeHttp.errorCode(for: URLError(.timedOut)) == "timeout")
    #expect(TiebaNativeHttp.errorCode(for: URLError(.cancelled)) == "cancelled")
    #expect(TiebaNativeHttp.errorCode(for: URLError(.dataNotAllowed)) == "data_not_allowed")
    #expect(TiebaNativeHttp.errorCode(for: URLError(.notConnectedToInternet)) == "not_connected")
    #expect(TiebaNativeHttp.errorCode(for: URLError(.cannotFindHost)) == "dns_error")
    #expect(TiebaNativeHttp.errorCode(for: URLError(.serverCertificateUntrusted)) == "bad_certificate")
    #expect(TiebaNativeHttp.errorCode(for: URLError(.appTransportSecurityRequiresSecureConnection)) == "ats_blocked")
    #expect(TiebaNativeHttp.errorCode(for: URLError(.cannotConnectToHost)) == "connection_error")
  }

  private func cookie(_ name: String, _ value: String, domain: String, path: String = "/") throws -> HTTPCookie {
    try #require(HTTPCookie(properties: [.name: name, .value: value, .domain: domain, .path: path]))
  }
}
