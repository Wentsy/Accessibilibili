import Foundation

enum SharedLink {
  // A re-signed IPA may have no shared container. Never require one to launch.
  static var inbox: URL? {
    FileManager.default.containerURL(
      forSecurityApplicationGroupIdentifier: "group.com.wentsy.piliplus.a11y"
    )?.appendingPathComponent("pending-bili-link.txt")
  }

  static func extract(_ text: String) -> String? {
    guard text.utf8.count <= 65536,
          let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
    else { return nil }
    for match in detector.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
      guard let url = match.url, let host = url.host?.lowercased(),
            ["https", "http"].contains(url.scheme?.lowercased() ?? ""),
            url.user == nil, url.password == nil, url.port == nil,
            host == "bilibili.com" || host.hasSuffix(".bilibili.com") ||
              ["b23.tv", "www.b23.tv", "bili2233.cn", "www.bili2233.cn"].contains(host),
            url.absoluteString.utf8.count <= 16384 else { continue }
      return url.absoluteString
    }
    return nil
  }
}
