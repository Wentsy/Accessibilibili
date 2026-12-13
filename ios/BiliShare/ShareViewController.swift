import UIKit
import UniformTypeIdentifiers

final class ShareViewController: UIViewController {
  private let status = UILabel()
  private let action = UIButton(type: .system)
  private var pending: String?
  private var candidates: [(NSItemProvider, String)] = []

  override func viewDidLoad() {
    super.viewDidLoad()
    view.backgroundColor = .systemBackground
    status.numberOfLines = 0
    status.font = .preferredFont(forTextStyle: .body)
    status.adjustsFontForContentSizeCategory = true
    status.text = "正在辨識 B 站連結"
    action.isHidden = true
    action.addTarget(self, action: #selector(copyLink), for: .touchUpInside)
    let done = UIButton(type: .system)
    done.setTitle("關閉", for: .normal)
    done.addTarget(self, action: #selector(finish), for: .touchUpInside)
    for button in [action, done] {
      button.titleLabel?.font = .preferredFont(forTextStyle: .headline)
      button.titleLabel?.adjustsFontForContentSizeCategory = true
      button.titleLabel?.numberOfLines = 0
      button.heightAnchor.constraint(greaterThanOrEqualToConstant: 48).isActive = true
    }
    let stack = UIStackView(arrangedSubviews: [status, action, done])
    stack.axis = .vertical
    stack.spacing = 12
    stack.translatesAutoresizingMaskIntoConstraints = false
    view.addSubview(stack)
    NSLayoutConstraint.activate([
      stack.leadingAnchor.constraint(equalTo: view.layoutMarginsGuide.leadingAnchor),
      stack.trailingAnchor.constraint(equalTo: view.layoutMarginsGuide.trailingAnchor),
      stack.centerYAnchor.constraint(equalTo: view.safeAreaLayoutGuide.centerYAnchor)
    ])
    for item in extensionContext?.inputItems as? [NSExtensionItem] ?? [] {
      for provider in item.attachments ?? [] {
        for type in [UTType.url, UTType.plainText, UTType.text] {
          if provider.hasItemConformingToTypeIdentifier(type.identifier) {
            candidates.append((provider, type.identifier))
          }
        }
      }
    }
    loadNext()
  }

  private func loadNext() {
    guard !candidates.isEmpty else {
      announce("沒有找到 B 站連結，請分享網址或含網址的文字。")
      return
    }
    let (provider, type) = candidates.removeFirst()
    provider.loadItem(forTypeIdentifier: type, options: nil) { [weak self] value, _ in
      let text = (value as? URL)?.absoluteString ?? (value as? String)
        ?? (value as? NSAttributedString)?.string
        ?? (value as? Data).flatMap { String(data: $0, encoding: .utf8) }
      let link = text.flatMap(SharedLink.extract)
      DispatchQueue.main.async {
        guard let self = self else { return }
        guard let link = link else { self.loadNext(); return }
        if let file = SharedLink.inbox,
           (try? link.write(to: file, atomically: true, encoding: .utf8)) != nil {
          self.announce("已收到連結。切換到 Accessibilibili 就會開啟。")
        } else {
          self.pending = link
          self.action.setTitle("複製 B 站連結並關閉", for: .normal)
          self.action.isHidden = false
          self.announce("請複製連結，再切換到 Accessibilibili 確認開啟。這會取代剪貼簿內容。")
        }
      }
    }
  }

  private func announce(_ message: String) {
    status.text = message
    UIAccessibility.post(notification: .screenChanged, argument: status)
  }

  @objc private func copyLink() {
    guard let link = pending else { return }
    UIPasteboard.general.setItems([[UTType.utf8PlainText.identifier: link,
      "com.wentsy.bililink": Data([1])]], options: [.localOnly: true])
    finish()
  }

  @objc private func finish() {
    extensionContext?.completeRequest(returningItems: nil, completionHandler: nil)
  }
}
