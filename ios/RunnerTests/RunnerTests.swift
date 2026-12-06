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

  private func cookie(_ name: String, _ value: String, domain: String, path: String = "/") throws -> HTTPCookie {
    try #require(HTTPCookie(properties: [.name: name, .value: value, .domain: domain, .path: path]))
  }
}
