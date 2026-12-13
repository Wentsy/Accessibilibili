import Foundation

enum SharedLink {
  // A re-signed IPA may have no shared container. Never require one to launch.
  static var inbox: URL? {
    FileManager.default.containerURL(
      forSecurityApplicationGroupIdentifier: "group.com.wentsy.piliplus.a11y"
    )?.appendingPathComponent("pending-bili-link.txt")
  }

  // Read the URL itself before falling back to system data detection.
  private static let web = try? NSRegularExpression(
    pattern: #"https?://[^\s<>"'，。！？、【】（）「」\[\]()\\]+"#, options: .caseInsensitive
  )

  static func extract(_ text: String) -> String? {
    guard text.utf8.count <= 65536 else { return nil }
    let input = text.replacingOccurrences(of: "\\&", with: "&")
      .replacingOccurrences(of: "\\_", with: "_")
    let range = NSRange(input.startIndex..., in: input)
    for match in web?.matches(in: input, range: range) ?? [] {
      guard let span = Range(match.range, in: input),
            let url = URL(string: String(input[span])) else { continue }
      if let link = validated(url) { return link }
    }
    guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
    else { return nil }
    for match in detector.matches(in: input, range: range) {
      if let url = match.url, let link = validated(url) { return link }
    }
    return nil
  }

  private static func validated(_ url: URL) -> String? {
    guard let host = url.host?.lowercased(),
          ["https", "http"].contains(url.scheme?.lowercased() ?? ""),
          url.user == nil, url.password == nil, url.port == nil,
          host == "bilibili.com" || host.hasSuffix(".bilibili.com") ||
            ["b23.tv", "www.b23.tv", "bili2233.cn", "www.bili2233.cn"].contains(host),
          url.absoluteString.utf8.count <= 16384 else { return nil }
    return url.absoluteString
  }
}
