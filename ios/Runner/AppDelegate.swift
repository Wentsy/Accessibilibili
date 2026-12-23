import AVFoundation
import Vision
import CoreImage
import Flutter
import UIKit

/// UITextView receives VoiceOver double-tap through accessibilityActivate(),
/// not through the ordinary tap gesture recognizer. While the emoji/more panel
/// is open the editor is intentionally read-only, so forward that activation
/// back to Flutter to switch to the keyboard before normal editing resumes.
private final class IOSAccessibleRichTextView: UITextView {
  var onReadOnlyAccessibilityActivate: (() -> Void)?
  var onEditableAccessibilityActivate: (() -> Bool)?

  override func accessibilityActivate() -> Bool {
    if !isEditable {
      onReadOnlyAccessibilityActivate?()
      return true
    }
    if onEditableAccessibilityActivate?() == true {
      return true
    }
    return super.accessibilityActivate()
  }

  override func deleteBackward() {
    var deletedAttachmentLabel: String?
    let selection = selectedRange

    if selection.length == 0 && selection.location > 0 {
      let attachmentIndex = selection.location - 1
      if attachmentIndex < textStorage.length,
         let attachment = textStorage.attribute(
           .attachment,
           at: attachmentIndex,
           effectiveRange: nil
         ) as? NSTextAttachment,
         let label = attachment.accessibilityLabel,
         !label.isEmpty {
        deletedAttachmentLabel = label
      }
    }

    // Keep the real edit path completely native. This still produces the same
    // one-character deletion delta that Dart uses to remove the RichTextItem.
    super.deleteBackward()

    // VoiceOver has no stable character-deletion feedback for NSTextAttachment:
    // it may read unrelated editor text or keyboard predictions. Only normalize
    // this one case; ordinary character deletion keeps the user's own feedback
    // settings untouched.
    guard UIAccessibility.isVoiceOverRunning,
          let deletedAttachmentLabel
    else {
      return
    }

    let announcement = NSAttributedString(
      string: "刪除 \(deletedAttachmentLabel)",
      attributes: [.accessibilitySpeechQueueAnnouncement: false]
    )
    DispatchQueue.main.async {
      UIAccessibility.post(notification: .announcement, argument: announcement)
    }
  }
}

/// VoiceOver may focus an NSTextAttachment as the active accessibility element
/// instead of the surrounding UITextView. Forward the double-tap from that
/// attachment back to the editor so named emotes do not block boundary jumps.
private final class IOSAccessibleTextAttachment: NSTextAttachment {
  var onAccessibilityActivate: (() -> Bool)?

  override func accessibilityActivate() -> Bool {
    onAccessibilityActivate?() ?? false
  }
}

private final class IOSRichTextEditorFactory: NSObject, FlutterPlatformViewFactory {
  private let messenger: FlutterBinaryMessenger

  init(messenger: FlutterBinaryMessenger) {
    self.messenger = messenger
    super.init()
  }

  func create(
    withFrame frame: CGRect,
    viewIdentifier viewId: Int64,
    arguments args: Any?
  ) -> FlutterPlatformView {
    IOSRichTextEditor(
      frame: frame,
      viewId: viewId,
      arguments: args,
      messenger: messenger
    )
  }

  func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol {
    FlutterStandardMessageCodec.sharedInstance()
  }
}

private final class IOSRichTextEditor: NSObject, FlutterPlatformView, UITextViewDelegate {
  private static let imageCache = NSCache<NSString, UIImage>()

  private let textView: IOSAccessibleRichTextView
  private let placeholderLabel = UILabel()
  private let channel: FlutterMethodChannel

  private var applyingFlutterState = false
  private var readOnly = false
  private var wantsFocusAfterReadOnlyActivation = false
  private var lastContentSignature = ""
  private var lastReportedHeight: CGFloat = 0
  private var imageTasks: [URLSessionDataTask] = []

  init(
    frame: CGRect,
    viewId: Int64,
    arguments: Any?,
    messenger: FlutterBinaryMessenger
  ) {
    textView = IOSAccessibleRichTextView(frame: frame)
    channel = FlutterMethodChannel(
      name: "accessibilibili/rich_text_editor/\(viewId)",
      binaryMessenger: messenger
    )
    super.init()

    configureTextView()
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self else {
        result(nil)
        return
      }
      self.handle(call: call, result: result)
    }

    if let args = arguments as? [String: Any] {
      applyState(args)
    }
  }

  deinit {
    channel.setMethodCallHandler(nil)
    imageTasks.forEach { $0.cancel() }
  }

  func view() -> UIView {
    textView
  }

  private func configureTextView() {
    textView.delegate = self
    textView.backgroundColor = .clear
    textView.isOpaque = false
    textView.isEditable = true
    textView.isSelectable = true
    textView.isScrollEnabled = true
    textView.alwaysBounceVertical = false
    textView.textContainerInset = .zero
    textView.textContainer.lineFragmentPadding = 0
    textView.font = UIFont.preferredFont(forTextStyle: .body)
    textView.textColor = .label
    textView.tintColor = .systemBlue
    textView.adjustsFontForContentSizeCategory = true
    textView.keyboardDismissMode = .interactive
    textView.onReadOnlyAccessibilityActivate = { [weak self] in
      self?.activateReadOnlyEditor()
    }
    textView.onEditableAccessibilityActivate = { [weak self] in
      self?.toggleAccessibilityBoundary() ?? false
    }

    placeholderLabel.textColor = .placeholderText
    placeholderLabel.numberOfLines = 1
    placeholderLabel.isAccessibilityElement = false
    placeholderLabel.translatesAutoresizingMaskIntoConstraints = false
    textView.addSubview(placeholderLabel)
    NSLayoutConstraint.activate([
      placeholderLabel.leadingAnchor.constraint(equalTo: textView.leadingAnchor),
      placeholderLabel.trailingAnchor.constraint(lessThanOrEqualTo: textView.trailingAnchor),
      placeholderLabel.topAnchor.constraint(equalTo: textView.topAnchor),
    ])

    let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap))
    tap.cancelsTouchesInView = false
    textView.addGestureRecognizer(tap)
  }

  private func handle(call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "setState":
      if let args = call.arguments as? [String: Any] {
        applyState(args)
      }
      result(nil)
    case "setFocus":
      let shouldFocus = call.arguments as? Bool ?? false
      if shouldFocus && !readOnly {
        textView.becomeFirstResponder()
      } else {
        textView.resignFirstResponder()
      }
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func activateReadOnlyEditor() {
    guard readOnly else { return }
    wantsFocusAfterReadOnlyActivation = true
    channel.invokeMethod("tap", arguments: nil)
  }

  private func toggleAccessibilityBoundary(announce: Bool = false) -> Bool {
    guard !readOnly else { return false }

    let textLength = (textView.text as NSString?)?.length ?? 0
    let selection = textView.selectedRange
    let destination = selection.length == 0 && selection.location == 0
      ? textLength
      : 0

    textView.selectedRange = NSRange(location: destination, length: 0)
    textView.scrollRangeToVisible(textView.selectedRange)
    textView.becomeFirstResponder()

    if announce && UIAccessibility.isVoiceOverRunning {
      let message = destination == 0 ? "插入點在開頭" : "插入點在結尾"
      DispatchQueue.main.async {
        UIAccessibility.post(notification: .announcement, argument: message)
      }
    }
    return true
  }

  @objc private func handleTap() {
    if readOnly {
      activateReadOnlyEditor()
    }
  }

  private func applyState(_ args: [String: Any]) {
    let text = args["text"] as? String ?? ""
    let emotes = args["emotes"] as? [[String: Any]] ?? []
    let fontSize = (args["fontSize"] as? NSNumber)?.doubleValue ?? 16
    let hintText = args["hintText"] as? String ?? ""
    let nextReadOnly = args["readOnly"] as? Bool ?? false
    let flutterHasFocus = args["hasFocus"] as? Bool ?? false
    let wasReadOnly = readOnly

    let base = (args["selectionBase"] as? NSNumber)?.intValue ?? text.utf16.count
    let extent = (args["selectionExtent"] as? NSNumber)?.intValue ?? base

    let signature = contentSignature(text: text, emotes: emotes, fontSize: fontSize)
    applyingFlutterState = true

    placeholderLabel.text = hintText
    placeholderLabel.font = UIFont.systemFont(ofSize: fontSize)
    textView.font = UIFont.systemFont(ofSize: fontSize)
    textView.typingAttributes = [
      .font: UIFont.systemFont(ofSize: fontSize),
      .foregroundColor: UIColor.label,
    ]

    if signature != lastContentSignature || textView.text != text {
      rebuildAttributedText(text: text, emotes: emotes, fontSize: fontSize)
      lastContentSignature = signature
    }

    readOnly = nextReadOnly
    textView.isEditable = !nextReadOnly
    textView.isSelectable = true
    if nextReadOnly {
      textView.resignFirstResponder()
    }

    let utf16Length = (text as NSString).length
    let safeBase = min(max(base, 0), utf16Length)
    let safeExtent = min(max(extent, 0), utf16Length)
    let location = min(safeBase, safeExtent)
    let length = abs(safeExtent - safeBase)
    textView.selectedRange = NSRange(location: location, length: length)
    textView.scrollRangeToVisible(textView.selectedRange)

    applyingFlutterState = false
    updatePlaceholder()
    reportHeightSoon()

    let shouldRestoreFocus = !nextReadOnly && (
      flutterHasFocus || (wasReadOnly && wantsFocusAfterReadOnlyActivation)
    )
    if shouldRestoreFocus {
      wantsFocusAfterReadOnlyActivation = false
      DispatchQueue.main.async { [weak self] in
        guard let self, !self.readOnly else { return }
        self.textView.becomeFirstResponder()
      }
    }
  }

  private func contentSignature(
    text: String,
    emotes: [[String: Any]],
    fontSize: Double
  ) -> String {
    var parts = [text, "|\(fontSize)"]
    for emote in emotes {
      let start = (emote["start"] as? NSNumber)?.intValue ?? -1
      let label = emote["label"] as? String ?? ""
      let url = emote["url"] as? String ?? ""
      parts.append("|\(start):\(label):\(url)")
    }
    return parts.joined()
  }

  private func rebuildAttributedText(
    text: String,
    emotes: [[String: Any]],
    fontSize: Double
  ) {
    imageTasks.forEach { $0.cancel() }
    imageTasks.removeAll()

    let font = UIFont.systemFont(ofSize: fontSize)
    let mutable = NSMutableAttributedString(
      string: text,
      attributes: [
        .font: font,
        .foregroundColor: UIColor.label,
      ]
    )
    let nsText = text as NSString

    for emote in emotes {
      guard let startNumber = emote["start"] as? NSNumber,
            let label = emote["label"] as? String,
            !label.isEmpty
      else {
        continue
      }

      let start = startNumber.intValue
      guard start >= 0, start < nsText.length else {
        continue
      }

      let range = NSRange(location: start, length: 1)
      guard nsText.substring(with: range) == "\u{FFFC}" else {
        continue
      }

      let attachment = IOSAccessibleTextAttachment()
      attachment.accessibilityLabel = label
      attachment.onAccessibilityActivate = { [weak self] in
        guard let self else { return false }
        if self.readOnly {
          self.activateReadOnlyEditor()
          return true
        }
        return self.toggleAccessibilityBoundary(announce: true)
      }
      attachment.bounds = CGRect(x: 0, y: -3, width: 22, height: 22)
      mutable.addAttribute(.attachment, value: attachment, range: range)

      if let urlString = emote["url"] as? String, !urlString.isEmpty {
        loadImage(urlString: urlString, attachment: attachment, range: range)
      }
    }

    textView.attributedText = mutable
    textView.typingAttributes = [
      .font: font,
      .foregroundColor: UIColor.label,
    ]
  }

  private func loadImage(
    urlString: String,
    attachment: NSTextAttachment,
    range: NSRange
  ) {
    let key = urlString as NSString
    if let cached = Self.imageCache.object(forKey: key) {
      attachment.image = cached
      return
    }

    guard let url = URL(string: urlString) else {
      return
    }

    let task = URLSession.shared.dataTask(with: url) { [weak self, weak attachment] data, _, _ in
      guard let self,
            let attachment,
            let data,
            let image = UIImage(data: data)
      else {
        return
      }

      Self.imageCache.setObject(image, forKey: key)
      DispatchQueue.main.async { [weak self, weak attachment] in
        guard let self, let attachment else { return }
        attachment.image = image
        self.textView.layoutManager.invalidateDisplay(forCharacterRange: range)
        self.textView.setNeedsDisplay()
      }
    }
    imageTasks.append(task)
    task.resume()
  }

  private func updatePlaceholder() {
    placeholderLabel.isHidden = !textView.text.isEmpty
  }

  private func composingRange() -> NSRange? {
    guard let marked = textView.markedTextRange else {
      return nil
    }
    let start = textView.offset(from: textView.beginningOfDocument, to: marked.start)
    let end = textView.offset(from: textView.beginningOfDocument, to: marked.end)
    guard start >= 0, end >= start else {
      return nil
    }
    return NSRange(location: start, length: end - start)
  }

  private func stateArguments(includeText: Bool) -> [String: Any] {
    let selection = textView.selectedRange
    let composing = composingRange()
    var args: [String: Any] = [
      "selectionBase": selection.location,
      "selectionExtent": selection.location + selection.length,
      "composingStart": composing?.location ?? -1,
      "composingEnd": composing.map { $0.location + $0.length } ?? -1,
    ]
    if includeText {
      args["text"] = textView.text ?? ""
    }
    return args
  }

  private func reportHeightSoon() {
    DispatchQueue.main.async { [weak self] in
      guard let self else { return }
      self.textView.layoutIfNeeded()
      let height = max(self.textView.contentSize.height, 1)
      guard abs(height - self.lastReportedHeight) > 0.5 else {
        return
      }
      self.lastReportedHeight = height
      self.channel.invokeMethod("heightChanged", arguments: Double(height))
    }
  }

  func textViewDidBeginEditing(_ textView: UITextView) {
    channel.invokeMethod("focusChanged", arguments: true)
  }

  func textViewDidEndEditing(_ textView: UITextView) {
    channel.invokeMethod("focusChanged", arguments: false)
  }

  func textViewDidChange(_ textView: UITextView) {
    guard !applyingFlutterState else { return }
    updatePlaceholder()
    channel.invokeMethod("stateChanged", arguments: stateArguments(includeText: true))
    reportHeightSoon()
  }

  func textViewDidChangeSelection(_ textView: UITextView) {
    guard !applyingFlutterState else { return }
    channel.invokeMethod(
      "selectionChanged",
      arguments: stateArguments(includeText: false)
    )
  }
}

/// These elements are returned only by the link rotor, never inserted into
/// accessibilityElements, so ordinary swipes still read one complete comment.
private final class IOSRotorLink: UIAccessibilityElement {
  var activate: (() -> Void)?
  override func accessibilityActivate() -> Bool {
    guard let activate = activate else { return false }
    activate()
    return true
  }
}

private final class IOSTextLinkRotor {
  private let channel: FlutterMethodChannel
  private weak var hostWindow: UIWindow?
  private var originalRotors: [UIAccessibilityCustomRotor]?
  private var rotor: UIAccessibilityCustomRotor?
  private var targets: [IOSRotorLink] = []
  private var activeId: Int?
  private var activeFocusedElement: NSObject?

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(
      name: "accessibilibili/text_link_rotor",
      binaryMessenger: messenger
    )
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self else {
        result(nil)
        return
      }

      switch call.method {
      case "focus":
        guard let args = call.arguments as? [String: Any],
              let id = args["id"] as? Int,
              let labels = args["labels"] as? [String]
        else {
          result(
            FlutterError(
              code: "invalid_rotor",
              message: "Invalid link rotor registration",
              details: nil
            )
          )
          return
        }

        self.registerFocus(id: id, labels: labels)
        result(nil)

      case "clear":
        if let id = call.arguments as? Int, self.activeId == id {
          self.clearFocus()
        }
        result(nil)

      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private func currentWindow() -> UIWindow? {
    UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .flatMap(\.windows)
      .first { $0.isKeyWindow }
      ?? UIApplication.shared.connectedScenes
        .compactMap { $0 as? UIWindowScene }
        .flatMap(\.windows)
        .first { !$0.isHidden && $0.alpha > 0 }
  }

  private func ensureRotorInstalled() {
    guard let window = currentWindow() else {
      return
    }

    if hostWindow !== window {
      if let oldWindow = hostWindow {
        oldWindow.accessibilityCustomRotors = originalRotors
      }
      hostWindow = window
      originalRotors = window.accessibilityCustomRotors
      window.accessibilityCustomRotors =
        (window.accessibilityCustomRotors ?? []) + [makeRotor()]
    } else if rotor == nil {
      window.accessibilityCustomRotors =
        (window.accessibilityCustomRotors ?? []) + [makeRotor()]
    }
  }

  private func makeRotor() -> UIAccessibilityCustomRotor {
    let rotor = UIAccessibilityCustomRotor(systemType: .link) {
      [weak self] predicate in
      guard let self,
            let activeId = self.activeId,
            !self.targets.isEmpty
      else {
        return nil
      }

      let current = predicate.currentItem.targetElement as? IOSRotorLink
      let forward = predicate.searchDirection == .next
      let index: Int

      if let current,
         let position = self.targets.firstIndex(where: { $0 === current }) {
        index = position + (forward ? 1 : -1)
      } else {
        index = forward ? 0 : self.targets.count - 1
      }

      guard self.targets.indices.contains(index) else {
        return nil
      }

      let target = self.targets[index]
      if let focused = self.activeFocusedElement {
        target.accessibilityFrame = focused.accessibilityFrame
      }

      guard self.activeId == activeId else {
        return nil
      }
      return UIAccessibilityCustomRotorItemResult(
        targetElement: target,
        targetRange: nil
      )
    }
    self.rotor = rotor
    return rotor
  }

  private func registerFocus(id: Int, labels: [String]) {
    guard UIAccessibility.isVoiceOverRunning, !labels.isEmpty else {
      clearFocus()
      return
    }

    activeId = id
    activeFocusedElement =
      UIAccessibility.focusedElement(using: .notificationVoiceOver) as? NSObject

    targets = labels.enumerated().map { index, label in
      let target = IOSRotorLink(accessibilityContainer: activeFocusedElement)
      target.isAccessibilityElement = true
      target.accessibilityLabel = label
      target.accessibilityTraits = .link
      target.accessibilityFrame =
        activeFocusedElement?.accessibilityFrame ?? .zero
      target.activate = { [weak self] in
        guard let self, self.activeId == id else {
          return
        }
        self.channel.invokeMethod(
          "activate",
          arguments: ["id": id, "index": index]
        )
      }
      return target
    }

    ensureRotorInstalled()
  }

  private func clearFocus() {
    activeId = nil
    activeFocusedElement = nil
    targets.removeAll()
  }
}

// Geometry in original frame coordinates. Only the middle 448 of 512
// columns are sampled. Leave the full survey responsible for edge text.
private struct CaptionWindow {
  let left: Double
  let right: Double
  let density: Double

  // Count occupied scanlines in eight-column tiles, independent of the
  // language. A second, much shorter typeface must flank both sides.
  static func layered(_ bright: [UInt32], _ visible: [UInt32]) -> Bool {
    guard bright.count == 56, visible.count == 56 else { return false }
    let heights = bright.map { $0.nonzeroBitCount }
    guard let peak = heights.max(), peak >= 12, peak <= 23 else { return false }
    let tall = heights.indices.filter { heights[$0] * 3 >= peak * 2 }
    guard tall.count >= 3, let left = tall.first, let right = tall.last,
          left >= 2, right < 54, right - left < tall.count * 2 else { return false }
    func small(_ i: Int) -> Bool {
      let h = visible[i].nonzeroBitCount
      return h >= 2 && h * 2 <= peak && heights[i] * 3 < peak
    }
    let before = max(0, left - 6)..<left
    let after = (right + 1)..<min(56, right + 7)
    return before.filter(small).count >= 2 && after.filter(small).count >= 2
  }

  // Probe only the subtitle strip, in fixed video coordinates. Ignore
  // sparse icon motion and reject large, bright scene changes.
  static func changed(_ old: Data, _ current: Data) -> Bool {
    guard current.count == 448, old.count == 448 else { return false }
    var ink = 0, delta = 0, active = 0, changed = 0
    for start in stride(from: 0, to: 448, by: 8) {
      var sum = 0, difference = 0
      for i in start..<(start + 8) {
        sum += Int(current[i])
        difference += abs(Int(current[i]) - Int(old[i]))
      }
      if sum >= 18 && sum <= 144 {
        active += 1
        if difference >= 15 { changed += 1 }
      }
      ink += sum
      delta += difference
    }
    return active >= 3 && changed >= 2 && ink >= 96 && ink < 4200 && delta >= 65
  }

  static func fit(_ ink: Data, generous: Bool) -> CaptionWindow? {
    guard ink.count == 448 else { return nil }
    var first = -1, last = -1, mass = 0, blocks = 0
    for x in stride(from: 0, to: 448, by: 8) {
      var sum = 0
      for i in x..<(x + 8) { sum += Int(ink[i]) }
      // Ignore sparse icon highlights. Reject broad white backgrounds.
      if sum < 18 { continue }
      if sum > 144 { return nil }
      // A short gap can be a speaker label, punctuation or a space.
      if last >= 0 && x - last > 32 { return nil }
      if first < 0 { first = x }
      last = x + 8
      mass += sum
      blocks += 1
    }
    guard blocks >= 3, mass >= 96, first > 0, last < 448 else { return nil }
    let mid = Double(first + last + 64) / 1024
    guard abs(mid - 0.5) <= 0.16 else { return nil }
    // Sparse punctuation can shift the apparent center of a short line.
    let center = abs(mid - 0.5) < 0.055 ? 0.5 : mid
    let padding = generous ? 0.115 : 0.065
    let half = Double(last - first) / 1024 + abs(mid - center) + padding
    guard center > half, center + half < 1 else { return nil }
    return CaptionWindow(left: center - half, right: center + half,
                         density: Double(mass) / Double(blocks * 192))
  }
}

/// Materialize just the subtitle strip before mpv recycles its video surface.
private enum CaptionVision {
  static let queue = DispatchQueue(label: "accessibilibili.caption.vision", qos: .userInitiated)
  private static let context = CIContext(options: [.cacheIntermediates: false])

  enum Pass: String { case normal, white, color }

  static func lines(_ frame: CVPixelBuffer, bottom: Double, top: Double,
                    retryLow: Double, retryHigh: Double, first: Pass, second: Pass,
                    previous: String?, learned: Bool, focusWidth: Double, probe: Data?) -> [String: Any] {
    let started = ProcessInfo.processInfo.systemUptime
    let baseline = (retryLow + retryHigh) / 2
    // Lazily sample once per frame. Reuse the profile for stroke comparison.
    var profile: Profile?
    func ink() -> Profile {
      if let existing = profile { return existing }
      let data = whiteColumns(frame, y: CGFloat(baseline))
      profile = data
      return data
    }
    if let prior = probe, !CaptionWindow.changed(prior, ink().columns) {
      return ["skip": true]
    }
    func fit() -> CaptionWindow? {
      return CaptionWindow.fit(ink().columns, generous: focusWidth > 0.5)
    }
    func read(_ pass: Pass) -> [[String: Any]] {
      let narrow = pass != .normal
      return recognize(frame, bottom: narrow ? retryLow : bottom,
                       top: narrow ? retryHigh : top, pass: pass,
                       window: learned && pass == .white ? fit() : nil)
    }
    // Schedule recovery from the last *selected* subtitle, before unrelated
    // desktop text or an expensive survey can consume the retry budget.
    let focused = (0.30...0.70).contains(focusWidth)
    // Reuse the existing first pass, preserving full-width relocation
    // surveys and a normal fallback if the brighter layer is unreadable.
    let layered = (focused || (learned && top < 1.29)) && ink().layered
    // Side panels and a playback bar can pull both retries off center.
    // Reserve the short recovery pass for the learned baseline, leaving
    // the wider retry and normal survey free to relocate the subtitle.
    let shortCrop = learned && focused && focusWidth < 0.5 && baseline < 0.30
    var measured = focused || layered ? fit() : nil
    if shortCrop, let fitBox = measured,
       abs((fitBox.left + fitBox.right) / 2 - 0.5) > 0.05 || fitBox.right - fitBox.left > 0.50 {
      measured = nil
    }
    let cropLow = shortCrop ? max(retryLow, baseline - 0.074) : retryLow
    let isolate = layered && measured != nil
    // A row of colored icons can defeat the normal crop estimator.
    // Try a brighter foreground on the first recovery width only.
    // The wider recovery pass can also encounter small dim icons below
    // bright text. Preserve a normal exposure for at least one retry.
    let suppressIcons = focused && !isolate && (focusWidth < 0.5
      ? ink().colorClutter : (!ink().colorClutter && ink().brightText))
    // Keep periodic wide surveys. Only isolate a centered color on a
    // known band, and fall back to the original image on a miss.
    let tint = learned && (focused || top < 1.29) ? ink().tint : nil
    if tint != nil { measured = fit() }
    let narrowFirst = focused || isolate || tint != nil
    var lines = narrowFirst
      ? recognize(frame, bottom: cropLow, top: retryHigh, pass: tint == nil ? .white : .color,
                  tint: tint, verify: true, window: measured, isolate: isolate || tint != nil, suppressIcons: suppressIcons, fallbackWidth: focusWidth)
      : read(first)
    if let hue = tint {
      for i in lines.indices { lines[i]["tint"] = hue }
    }
    // During a survey, desktop labels outside the learned subtitle row
    // must not consume the one available narrow retry.
    let checkBand = !narrowFirst && learned && first == .normal
    let needsRecovery = !hasChinese(lines.filter { row in
      guard checkBand else { return true }
      guard let y = row["y"] as? Double else { return false }
      return (retryLow...retryHigh).contains(y)
    })
    // An extra probe never consumes the full survey or creates a blank
    // turn. The regular scan remains due at its original deadline.
    if probe != nil && needsRecovery { return ["skip": true] }
    if needsRecovery, ProcessInfo.processInfo.systemUptime - started < 0.32 {
      let retry = read(narrowFirst ? .normal : second)
      if lines.isEmpty || (narrowFirst && !retry.isEmpty) || hasChinese(retry) {
        // Retain a second speaker when the retry recovered only one row.
        let extra: [[String: Any]] = checkBand ? lines.filter { row in
          guard let y = row["y"] as? Double else { return false }
          return y < retryLow || y > retryHigh
        } : []
        lines = (retry + extra).sorted {
          ($0["y"] as? Double ?? 0) > ($1["y"] as? Double ?? 0)
        }
      }
    }
    // Compare the original pixels, independent of the OCR pass and its zoom.
    let chinese = lines.indices.filter { hasChinese([lines[$0]]) }
    // Extra desktop text should not disable the stroke comparison. Sample
    // at most one row, and only when the learned band disambiguates it.
    let targets = chinese.count == 1 ? chinese : chinese.filter { index in
      guard learned, let y = lines[index]["y"] as? Double else { return false }
      return abs(y - baseline) < 0.055
    }
    if targets.count == 1, let index = targets.first,
       let y = lines[index]["y"] as? Double,
       let height = lines[index]["height"] as? Double,
       height >= 0.07, height <= 0.19 {
      let sampleY = learned && abs(y - baseline) < 0.04 ? baseline : y
      let strokes = sampleY == baseline ? ink() : whiteColumns(frame, y: CGFloat(sampleY))
      lines[index]["ink"] = FlutterStandardTypedData(bytes: strokes.columns)
      // Verify a new line on this same frame before speech. Never run a
      // third Vision request, wait for a future frame or queue a correction.
      if probe == nil, chinese.count == 1, !needsRecovery, let text = lines[index]["text"] as? String, text != previous,
         ProcessInfo.processInfo.systemUptime - started < 0.22 {
        let radius = min(0.22, max(0.10, height * 0.86))
        let check: Pass = tint != nil ? .normal : (narrowFirst || first == .white ? .color : .white)
        // Never crop out a name or digits already seen in the survey.
        var verification: CaptionWindow?
        if check == .white, let candidate = CaptionWindow.fit(strokes.columns, generous: false),
           let left = lines[index]["left"] as? Double, left > candidate.left,
           let right = lines[index]["right"] as? Double, right < candidate.right {
          verification = candidate
        }
        let alternatives = recognize(frame, bottom: max(0, y - radius),
                                     top: min(1.3, y + radius), pass: check, verify: true,
                                     window: verification, isolate: check == .white && strokes.layered,
                                     referenceScale: lines[index]["scale"] as? Double,
                                     sharpness: strokes.sharpness)
        let matches = alternatives.filter { row in
          guard let otherY = row["y"] as? Double else { return false }
          return abs(otherY - y) < height * 0.45 && hasChinese([row])
        }
        if matches.count == 1, let alternate = matches.first {
          if alternate["isolated"] as? Bool == true {
            lines[index]["alternateIsolated"] = true
          }
          lines[index]["alternateChoices"] = alternate["choices"]
          lines[index]["alternate"] = alternate["text"]
          lines[index]["alternateConfidence"] = alternate["confidence"]
        }
      }
    }
    // Only transfer secondary strings for a verified disagreement.
    for i in lines.indices {
      if lines[i]["alternate"] == nil {
        lines[i].removeValue(forKey: "choices")
      }
      lines[i].removeValue(forKey: "scale")
    }
    return ["lines": lines]
  }

  // A one-dimensional brightness profile, not a retained video frame.
  private struct Profile {
    let columns: Data
    let layered: Bool
    let sharpness: Double
    let colorClutter: Bool
    let brightText: Bool
    let tint: Int?
  }

  private static func whiteColumns(_ frame: CVPixelBuffer, y: CGFloat) -> Profile {
    let source = CIImage(cvPixelBuffer: frame)
    let bounds = source.extent
    let center = (y * 20).rounded() / 20
    let height = bounds.height / 20
    let low = max(0, bounds.height * 0.32 * center - height / 2)
    let strip = CGRect(x: bounds.minX, y: bounds.minY + low,
                       width: bounds.width, height: height)
    let band = source.cropped(to: strip)
      .transformed(by: CGAffineTransform(translationX: -strip.minX, y: -strip.minY))
      .transformed(by: CGAffineTransform(scaleX: 512 / strip.width, y: 24 / height))
    var pixels = [UInt8](repeating: 0, count: 512 * 24 * 4)
    pixels.withUnsafeMutableBytes { buffer in
      guard let base = buffer.baseAddress else { return }
      context.render(band, toBitmap: base, rowBytes: 512 * 4,
                     bounds: CGRect(x: 0, y: 0, width: 512, height: 24),
                     format: .RGBA8, colorSpace: CGColorSpaceCreateDeviceRGB())
    }
    var columns = [UInt8](repeating: 0, count: 448)
    // Six opponent directions (R,G,B and their complements). Use the
    // existing tiny sample. Reject solid fills, edge logos and scattered UI.
    var colors = [UInt8](repeating: 0, count: 6 * 448)
    var bright = [UInt32](repeating: 0, count: 56)
    var visible = bright
    var white = 0, core = 0, colored = 0, highlights = 0
    for row in 0..<24 {
      let bit = UInt32(1) << row
      for x in 32..<480 {
        let i = (row * 512 + x) * 4
        let value = min(pixels[i], pixels[i + 1], pixels[i + 2])
        let r = Int(pixels[i]), g = Int(pixels[i + 1]), b = Int(pixels[i + 2])
        let high = max(r,g,b), low = min(r,g,b)
        if high >= 130 && high - low >= 68 {
          let mid = r + g + b - high - low
          let primary = high - mid >= mid - low
          let extreme = primary ? high : low
          let hue = (primary ? 0 : 3) + (r == extreme ? 0 : (g == extreme ? 1 : 2))
          colors[hue * 448 + x - 32] += 1
        }
        if x >= 156 && x < 356 {
          if value > 205 { highlights += 1 }
          if Int(max(pixels[i], pixels[i + 1], pixels[i + 2])) - Int(value) > 65 {
            colored += 1
          }
        }
        let tile = (x - 32) / 8
        if value >= 96 { visible[tile] |= bit }
        if value > 160 {
          bright[tile] |= bit
          white += 1
          if value >= 220 { core += 1 }
          columns[x - 32] += 1
        }
      }
    }
    // Use the share of bright stroke cores as a contrast proxy. Avoid
    // sharpening saturated edges or amplifying a nearly empty strip.
    let fraction = Double(core) / Double(max(1, white))
    let sharpness = white < 96 || fraction > 0.65 ? 0.15 : (fraction < 0.3 ? 0.42 : 0.30)
    var tint: Int?
    var best = 0
    for hue in 0..<6 {
      let start = hue * 448
      let slice = colors[start..<(start + 448)]
      let mass = slice.reduce(0) { $0 + Int($1) }
      guard mass >= 96, mass > best, mass < 3900,
            let left = slice.firstIndex(where: { $0 >= 3 }),
            let right = slice.lastIndex(where: { $0 >= 3 }),
            right - left >= 22, abs(left + right - 2 * start - 447) < 68,
            mass < (right - left + 1) * 14,
            let box = CaptionWindow.fit(Data(slice), generous: false),
            abs(box.left + box.right - 1) < 0.10 else { continue }
      tint = hue
      best = mass
      columns = Array(slice)
    }
    return Profile(columns: Data(columns), layered: CaptionWindow.layered(bright, visible),
                   sharpness: sharpness,
                   colorClutter: colored >= 240 && highlights >= 100 && highlights < 1800,
                   brightText: highlights >= 160 && highlights < 1350 && fraction >= 0.22, tint: tint)
  }

  private static func hasChinese(_ rows: [[String: Any]]) -> Bool {
    rows.contains { row in
      guard let text = row["text"] as? String else { return false }
      // A stray icon can introduce letters rejected by the Dart language filter.
      guard text.range(of: #"\p{Han}"#, options: .regularExpression) != nil else { return false }
      let other = text.replacingOccurrences(of: #"[\p{Han}\p{Latin}]"#, with: "",
                                            options: .regularExpression)
      return other.rangeOfCharacter(from: .letters) == nil
    }
  }

  private static func recognize(_ frame: CVPixelBuffer, bottom: Double, top: Double,
                                pass: Pass, tint: Int? = nil, verify: Bool = false, window: CaptionWindow? = nil,
                                isolate: Bool = false, suppressIcons: Bool = false, fallbackWidth: Double = 0,
                                referenceScale: Double? = nil, sharpness: Double? = nil) -> [[String: Any]] {
    let centered = window != nil || fallbackWidth > 0
    let source = CIImage(cvPixelBuffer: frame)
    let bounds = source.extent
    guard bounds.width > 0, bounds.height > 0 else { return [] }
    // Core Image uses a lower-left origin.
    let unit = bounds.height * 0.32
    let low = floor(unit * CGFloat(bottom))
    let high = ceil(unit * CGFloat(top))
    let fallback = centered ? (1 - fallbackWidth) / 2 : 0
    let inset = floor(bounds.width * CGFloat(window?.left ?? fallback))
    let end = ceil(bounds.width * CGFloat(window?.right ?? (1 - fallback)))
    let strip = CGRect(x: bounds.minX + inset, y: bounds.minY + low,
                       width: end - inset, height: high - low)
    var band = source.cropped(to: strip)
    if let hue = tint {
      // Project chroma onto the chosen axis. Neutral paper, black labels
      // and white subtitles all map to white regardless of brightness.
      let sign: CGFloat = hue < 3 ? 1 : -1
      func coefficient(_ channel: Int) -> CGFloat {
        sign * (channel == hue % 3 ? -2.4 : 1.2)
      }
      let axis = CIVector(x: coefficient(0), y: coefficient(1), z: coefficient(2), w: 0)
      band = band.applyingFilter("CIColorMatrix", parameters: [
        "inputRVector": axis, "inputGVector": axis, "inputBVector": axis,
        "inputBiasVector": CIVector(x: 1.16, y: 1.16, z: 1.16, w: 0)
      ]).applyingFilter("CIColorClamp")
    } else if pass == .white {
      // Preserve white strokes while suppressing colored taskbar icons.
      // In linear RGB, map approximately sRGB 140...240 to black...white.
      let density = window?.density ?? 0.25
      // Lift the black point only for overlapping text. Keep the
      // original color pass independent as a second reading.
      let gain: CGFloat = suppressIcons ? 2.7 : (isolate ? 2.05 : (density > 0.38 ? 1.85 : 1.65))
      let base: CGFloat = density < 0.16 ? -0.32 : (density > 0.38 ? -0.65 : -0.43)
      let bias: CGFloat = suppressIcons ? -1.62 : (isolate ? -0.94 : base)
      band = band.applyingFilter("CIMinimumComponent")
        .applyingFilter("CIColorMatrix", parameters: [
          "inputRVector": CIVector(x: gain, y: 0, z: 0, w: 0),
          "inputGVector": CIVector(x: 0, y: gain, z: 0, w: 0),
          "inputBVector": CIVector(x: 0, y: 0, z: gain, w: 0),
          "inputBiasVector": CIVector(x: bias, y: bias, z: bias, w: 0)
        ])
    }
    // Keep 720p glyphs intact. A tracked strip is cheaper than a wide
    // survey, so preserve more detail there on higher-resolution sources.
    let widthLimit: CGFloat = strip.height <= bounds.height * 0.25 ? 1440 : 1280
    let normalScale = bounds.width < 960 ? min(1.5, 960 / bounds.width)
                                         : min(1, widthLimit / bounds.width)
    // Target ~36 px glyphs from the learned row height. Cap width and
    // output pixel count even for a very narrow crop on a large source.
    var scale: CGFloat
    if window != nil {
      let glyph = max(1, strip.height / 1.8)
      let target = min(3, max(1, (144 / glyph).rounded() / 4))
      scale = min(target, 1728 / strip.width, sqrt(240000 / (strip.width * strip.height)))
    } else {
      scale = pass != .normal ? min(2, 1728 / bounds.width) : normalScale
    }
    // Only change the verification pass. When both views would sample
    // almost identical pixels, use a smaller or less downsampled view.
    if let reference = referenceScale.map({ CGFloat($0) }),
       abs(scale - reference) < reference * 0.15 {
      let limit = min(1728 / strip.width, sqrt(240000 / (strip.width * strip.height)))
      if reference >= 1.4 {
        scale = max(1, reference * 0.75)
      } else if limit >= reference * 1.2 {
        scale = min(limit, reference * 1.35)
      }
    }
    var cropped = band.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
    // Sharpen only the enlarged verification strip, leaving normal OCR intact.
    if (verify || window != nil) && scale > 1.15 {
      cropped = cropped.applyingFilter("CISharpenLuminance", parameters: ["inputSharpness": sharpness ?? (scale > 2.2 ? 0.45 : 0.35)])
    }
    guard let image = context.createCGImage(cropped, from: cropped.extent.integral)
    else { return [] }

    let request = VNRecognizeTextRequest()
    request.recognitionLevel = .accurate
    request.recognitionLanguages = ["zh-Hans", "zh-Hant", "en-US"]
    request.usesLanguageCorrection = verify
    request.minimumTextHeight = .init(0.045 * unit / strip.height)
    do {
      try VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
    } catch {
      return []
    }
    // Vision can split English names out of a Chinese sentence. Reassemble
    // adjacent fragments on the same baseline before checking centering.
    var rows: [[(box: CGRect, text: String, confidence: Float, choices: [String])]] = []
    let observations = (request.results ?? []).sorted {
      $0.boundingBox.midY > $1.boundingBox.midY
    }
    for observation in observations {
      // Keep watermark thresholds and tracking in fixed video coordinates.
      let raw = observation.boundingBox
      // Reproject both axes before joining fragments and comparing strokes.
      let box = CGRect(x: (inset + raw.minX * strip.width) / bounds.width,
                       y: (low + raw.minY * strip.height) / unit,
                       width: raw.width * strip.width / bounds.width,
                       height: raw.height * strip.height / unit)
      guard box.height < 0.48 else { continue }
      let readings = observation.topCandidates((0.07...0.19).contains(box.height) ? 3 : 1)
      guard let candidate = readings.first else { continue }
      // A quote or ellipsis can lower confidence for the whole observation.
      // Only a focused retry may offer a weak candidate for cross-frame voting.
      if candidate.confidence < 0.45 {
        guard centered, candidate.confidence >= 0.2 else { continue }
        let hanCount = candidate.string.unicodeScalars.filter {
          (0x3400...0x9FFF).contains($0.value)
        }.count
        // Check the name after joining. Vision may return it separately.
        guard hanCount >= 2 else { continue }
      }
      // A tiny corner credit can share the English subtitle baseline.
      // Remove it before joining fragments, while its own bounds are known.
      let atEdge = box.maxX <= 0.18 || box.minX >= 0.82
      if atEdge && box.midY < 0.40 && box.height <= 0.095 { continue }
      let choices = readings.dropFirst().filter {
        $0.confidence >= 0.40 && $0.confidence >= candidate.confidence - 0.18
      }.map { $0.string }
      if let index = rows.firstIndex(where: { row in
        guard let anchor = row.first?.box else { return false }
        return abs(anchor.midY - box.midY) < min(anchor.height, box.height) * 0.45
      }) {
        rows[index].append((box, candidate.string, candidate.confidence, choices))
      } else {
        rows.append([(box, candidate.string, candidate.confidence, choices)])
      }
    }
    var lines: [[String: Any]] = []
    func addLine(_ span: CGRect, _ words: [String], _ confidence: Float, _ options: [[String]]) {
      guard !span.isNull, abs(span.midX - 0.5) <= 0.20 else { return }
      // Never promote the middle of a long line cut off by the crop.
      if centered {
        let margin = strip.width * 0.04
        let center = (inset + end) / (2 * bounds.width)
        guard span.minX > (inset + margin) / bounds.width,
              span.maxX < (end - margin) / bounds.width,
              abs(span.midX - center) < 0.065 else { return }
      }
      if confidence < 0.45 {
        let line = words.joined(separator: " ")
        let count = line.unicodeScalars.filter { (0x3400...0x9FFF).contains($0.value) }.count
        if count < 3 {
          guard abs(span.midX - 0.5) < 0.08,
                line.range(
                  of: #"^\s*(?:[A-Za-z][\w.-]{0,15}\s*[:：]\s*)?[A-Za-z][A-Za-z'’-]{1,19}\s*\p{Han}\s*\p{Han}[?？!！。]?\s*$"#,
                  options: .regularExpression) != nil else { return }
        }
      }
      // Vary only one fragment. Do not synthesize combinations of guesses.
      var choices: [String] = []
      for i in options.indices where choices.count < 6 {
        for option in options[i] where choices.count < 6 {
          var copy = words
          copy[i] = option
          choices.append(copy.joined(separator: " "))
        }
      }
      lines.append(["scale": Double(scale), "choices": choices, "text": words.joined(separator: " "), "pass": pass.rawValue,
                    "centered": centered, "isolated": isolate,
                    "confidence": Double(confidence),
                    "left": Double(span.minX), "right": Double(span.maxX),
                    "y": Double(span.midY), "height": Double(span.height)])
    }
    for row in rows {
      var span = CGRect.null
      var words: [String] = []
      var options: [[String]] = []
      var confidence: Float = 1
      let tallest = row.map { $0.box.height }.max() ?? 0
      for part in row.sorted(by: { $0.box.minX < $1.box.minX }) {
        // Drop tiny console fragments before joining a mixed-language row.
        // Keep paths rendered at the same size as the dialogue.
        if part.box.height < tallest * 0.68,
           part.text.range(of: #"\b[A-Za-z]\s*[:：]\s*[\\/＼]"#,
                           options: .regularExpression) != nil { continue }
        if !span.isNull && part.box.minX - span.maxX > 0.08 {
          addLine(span, words, confidence, options)
          span = .null
          words.removeAll()
          options.removeAll()
          confidence = 1
        }
        span = span.union(part.box)
        words.append(part.text)
        options.append(part.choices)
        confidence = min(confidence, part.confidence)
      }
      addLine(span, words, confidence, options)
    }
    return lines
  }
}

/// Caption speech is independent of accessibility announcements and does not
/// move focus. Yield to VoiceOver when the user navigates to another element.
private final class IOSCaptionSpeech: NSObject, AVSpeechSynthesizerDelegate {
  private let channel: FlutterMethodChannel
  private let synthesizer = AVSpeechSynthesizer()
  private var pendingSpeech = Set<ObjectIdentifier>()
  private var waitingReply: (text: String, rate: Float, expires: TimeInterval)?
  private lazy var captionVoice = AVSpeechSynthesisVoice(language: "zh-CN")
  private var voiceOverQuietUntil: TimeInterval = 0

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: "accessibilibili/cc_speech", binaryMessenger: messenger)
    super.init()
    synthesizer.delegate = self
    synthesizer.usesApplicationAudioSession = true
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self else { result(nil); return }
      switch call.method {
      case "recognize":
        guard UIApplication.shared.applicationState == .active,
              let args = call.arguments as? [String: Any],
              let textureID = (args["id"] as? NSNumber)?.int64Value,
              let bottom = (args["bottom"] as? NSNumber)?.doubleValue,
              let top = (args["top"] as? NSNumber)?.doubleValue,
              let retryLow = (args["retryLow"] as? NSNumber)?.doubleValue,
              let retryHigh = (args["retryHigh"] as? NSNumber)?.doubleValue,
              let first = CaptionVision.Pass(rawValue: args["first"] as? String ?? ""),
              let second = CaptionVision.Pass(rawValue: args["second"] as? String ?? ""),
              retryLow >= 0, retryHigh <= 1.3, (0.08...0.45).contains(retryHigh - retryLow),
              bottom >= 0, top <= 1.3, top - bottom >= 0.3
        else { result(nil); return }
        let previous = args["previous"] as? String
        let learned = args["learned"] as? Bool ?? false
        let probe = (args["probe"] as? FlutterStandardTypedData)?.data
        let focusWidth = (args["focusWidth"] as? NSNumber)?.doubleValue ?? 0
        PipPlugin.nextCaptionFrame(textureID) { frame in
          guard let frame, UIApplication.shared.applicationState == .active else {
            result(nil)
            return
          }
          CaptionVision.queue.async {
            let lines = autoreleasepool {
              CaptionVision.lines(frame, bottom: bottom, top: top,
                                  retryLow: retryLow, retryHigh: retryHigh,
                                  first: first, second: second, previous: previous,
                                  learned: learned, focusWidth: focusWidth, probe: probe)
            }
            DispatchQueue.main.async { result(lines) }
          }
        }
      case "speak":
        if let args = call.arguments as? [String: Any], let text = args["text"] as? String {
          let ocr = args["ocr"] as? Bool ?? false
          if ocr && UIAccessibility.isVoiceOverRunning &&
              ProcessInfo.processInfo.systemUptime < self.voiceOverQuietUntil {
            result("focus")
            return
          }
          let waiting = ocr && (args["append"] as? Bool ?? false) && self.pendingSpeech.count >= 2
          self.speak(
            text,
            append: args["append"] as? Bool ?? false,
            ocr: ocr,
            ratePercent: (args["ratePercent"] as? NSNumber)?.floatValue ?? 150
          )
          if ocr {
            result(waiting ? "waiting" : "submitted")
            return
          }
        }
        result(nil)
      case "stop":
        self.halt()
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    let notifications = NotificationCenter.default
    notifications.addObserver(
      self, selector: #selector(focusChanged(_:)),
      name: UIAccessibility.elementFocusedNotification, object: nil
    )
    notifications.addObserver(
      self, selector: #selector(leaveForeground(_:)),
      name: UIApplication.willResignActiveNotification, object: nil
    )
  }

  @objc private func focusChanged(_ notification: Notification) {
    guard UIAccessibility.isVoiceOverRunning else { return }
    voiceOverQuietUntil = ProcessInfo.processInfo.systemUptime + 1.2
    halt()
  }

  @objc private func leaveForeground(_ notification: Notification) {
    halt()
  }

  private func halt() {
    waitingReply = nil
    pendingSpeech.removeAll()
    synthesizer.stopSpeaking(at: .immediate)
  }

  func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
    guard pendingSpeech.remove(ObjectIdentifier(utterance)) != nil,
          let reply = waitingReply else { return }
    waitingReply = nil
    if ProcessInfo.processInfo.systemUptime <= reply.expires {
      speak(reply.text, append: true, ocr: true, ratePercent: reply.rate)
    }
  }

  func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
    pendingSpeech.remove(ObjectIdentifier(utterance))
  }

  private func speak(_ text: String, append: Bool, ocr: Bool, ratePercent: Float) {
    // Keep only the latest rapid reply outside the synthesizer. A seek,
    // focus change, pause or replacement clears it along with spoken audio.
    if ocr && append && pendingSpeech.count >= 2 {
      waitingReply = (text, ratePercent, ProcessInfo.processInfo.systemUptime + 1.2)
      return
    }
    if !append || pendingSpeech.count >= 2 { halt() }
    guard UIApplication.shared.applicationState == .active,
          !text.isEmpty,
          (!UIAccessibility.isVoiceOverRunning ||
           ProcessInfo.processInfo.systemUptime >= voiceOverQuietUntil)
    else { return }

    let utterance = AVSpeechUtterance(string: text)
    utterance.voice = captionVoice
    // The iPhone test did not inherit the rotor rate. Use the explicit rate.
    let boundedPercent = ratePercent.isFinite ? min(max(ratePercent, 50), 200) : 150
    utterance.rate = min(
      AVSpeechUtteranceMaximumSpeechRate,
      max(AVSpeechUtteranceMinimumSpeechRate, AVSpeechUtteranceDefaultSpeechRate * boundedPercent / 100)
    )
    pendingSpeech.insert(ObjectIdentifier(utterance))
    synthesizer.speak(utterance)
  }
}

// VoiceOver owns its own speech queue. This best-effort warm-up only asks
// AVFoundation to render fixed samples into memory, never to play them.
private final class MixedLanguageWarmup: @unchecked Sendable {
  private let queue = DispatchQueue(label: "accessibilibili.voiceWarmup", qos: .utility)
  private var synthesizer: AVSpeechSynthesizer?
  private var scheduled = false // main thread only
  private var requested = Set<String>() // main thread only

  @MainActor func schedule() {
    guard !scheduled, UIAccessibility.isVoiceOverRunning,
          UIApplication.shared.applicationState == .active else { return }
    scheduled = true
    let samples = [
      ("ja-JP", "\u{3042}"), ("ko-KR", "\u{AC00}"), ("ru-RU", "\u{434}\u{430}"),
      ("th-TH", "\u{0E21}\u{0E32}"), ("el-GR", "\u{3BD}\u{3B1}\u{3B9}")
    ]
    let pending = samples.filter { !requested.contains($0.0) }
    for (index, sample) in pending.enumerated() {
      DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(900 + index * 1500)) {
        [weak self] in
        guard let self else { return }
        if index == pending.count - 1 { self.scheduled = false }
        guard UIAccessibility.isVoiceOverRunning,
              UIApplication.shared.applicationState == .active,
              self.requested.insert(sample.0).inserted else { return }
        self.queue.async { self.render(sample.0, sample.1) }
      }
    }
  }

  // Confine this dedicated synthesizer to the serial queue. Keep it separate
  // from video captions and never post announcements or change audio sessions.
  private func render(_ language: String, _ sample: String) {
    guard let voice = AVSpeechSynthesisVoice(language: language) else { return }
    let engine = synthesizer ?? AVSpeechSynthesizer()
    synthesizer = engine
    let utterance = AVSpeechUtterance(string: sample)
    utterance.voice = voice
    engine.write(utterance, toBufferCallback: { _ in })
  }
}

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private let languageWarmup = MixedLanguageWarmup()

  @objc private func scheduleLanguageWarmup(_ notification: Notification) {
    languageWarmup.schedule()
  }

  private var accessibilityChannel: FlutterMethodChannel?
  private var videoPhotoExporter: VideoPhotoExporter?
  private var textLinkRotor: IOSTextLinkRotor?
  private var captionSpeech: IOSCaptionSpeech?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    for name in [UIApplication.didBecomeActiveNotification,
                 UIAccessibility.voiceOverStatusDidChangeNotification] {
      NotificationCenter.default.addObserver(
        self, selector: #selector(scheduleLanguageWarmup(_:)), name: name, object: nil
      )
    }
    application.applicationSupportsShakeToEdit = false // Disable shake to undo
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "PipPlugin") {
      PipPlugin.register(with: registrar)
    }
    textLinkRotor = IOSTextLinkRotor(messenger: engineBridge.applicationRegistrar.messenger())
    videoPhotoExporter = VideoPhotoExporter(messenger: engineBridge.applicationRegistrar.messenger())
    captionSpeech = IOSCaptionSpeech(messenger: engineBridge.applicationRegistrar.messenger())

    if let registrar = engineBridge.pluginRegistry.registrar(
      forPlugin: "AccessibilibiliRichTextEditor"
    ) {
      registrar.register(
        IOSRichTextEditorFactory(messenger: registrar.messenger()),
        withId: "accessibilibili/rich_text_editor"
      )
    }

    let channel = FlutterMethodChannel(
      name: "accessibilibili/accessibility",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    accessibilityChannel = channel

    channel.setMethodCallHandler { [weak self] call, result in
      switch call.method {
      case "pendingBiliLink":
        Task { @MainActor in
          let board = UIPasteboard.general
          let defaults = UserDefaults.standard
          let key = "handledBiliLinkRevisionV3"
          let revision = board.changeCount
          if let file = SharedLink.inbox,
             let raw = try? String(contentsOf: file, encoding: .utf8),
             let link = SharedLink.extract(raw) {
            try? FileManager.default.removeItem(at: file)
            defaults.set(revision, forKey: key)
            result(["link": link, "shared": true])
            return
          }
          guard defaults.object(forKey: key) as? Int != revision,
                board.hasStrings || board.hasURLs else { result(nil); return }
          if #available(iOS 16.0, *), !board.hasURLs,
             !board.contains(pasteboardTypes: ["com.wentsy.bililink"]) {
            let patterns = try? await board.detectedPatterns(for: [\.links, \.probableWebURL])
            if patterns?.isEmpty == true { result(nil); return }
          }
          guard board.changeCount == revision,
                UIApplication.shared.applicationState == .active else { result(["retry": true]); return }
          // Browsers can provide the page title and URL as separate representations.
          // Never send unrelated clipboard text across the Flutter bridge.
          var link = board.string.flatMap(SharedLink.extract)
          if link == nil && board.hasURLs {
            link = board.url.flatMap { SharedLink.extract($0.absoluteString) }
          }
          if link == nil && board.hasStrings {
            link = board.strings?.lazy.compactMap { SharedLink.extract($0) }.first
          }
          if link == nil && board.hasURLs {
            link = board.urls?.lazy.compactMap { SharedLink.extract($0.absoluteString) }.first
          }
          guard let link = link else { result(nil); return }
          // Permission prompts may refresh the pasteboard. Keep the validated
          // snapshot, and acknowledge only its original revision.
          Self.confirmBiliLink(link, revision: revision, key: key, result: result)
        }
      case "enableEdgeReading":
        guard let self else { result(false); return }
        if #available(iOS 27.0, *) {
          VoiceOverTouchTarget.channel = self.accessibilityChannel
          NotificationCenter.default.removeObserver(
            self, name: UIAccessibility.elementFocusedNotification, object: nil
          )
          NotificationCenter.default.addObserver(
            self, selector: #selector(self.readingFocusChanged(_:)),
            name: UIAccessibility.elementFocusedNotification, object: nil
          )
          result(true)
        } else {
          result(false)
        }
      case "pageScrolled":
        if UIAccessibility.isVoiceOverRunning {
          // pageScrolled is the UIKit-native accessibility notification for a
          // completed VoiceOver scroll gesture. An empty position string keeps
          // the native scroll cue without adding extra spoken wording.
          UIAccessibility.post(notification: .pageScrolled, argument: call.arguments as? String ?? "")
        }
        result(nil)
      case "setRichTextEmotes":
        // Legacy Flutter rich-text fields may still send this while other
        // screens migrate to the native iOS editor. No runtime swizzle is used.
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  // Flutter only dispatches didGainAccessibilityFocus for nodes with an
  // explicit handler. Forward just the node ID for ordinary rows. Never
  // change UIKit focus or send a page-scrolled notification here.
  @objc private func readingFocusChanged(_ notification: Notification) {
    guard UIAccessibility.isVoiceOverRunning,
          let element = notification.userInfo?[UIAccessibility.focusedElementUserInfoKey] as? NSObject,
          let semantics = NSClassFromString("SemanticsObject"),
          element.isKind(of: semantics) else { return }
    guard element.responds(to: NSSelectorFromString("uid")),
          let uid = element.value(forKey: "uid") as? NSNumber else { return }
    let identifier = (element as? UIAccessibilityElement)?.accessibilityIdentifier
    if identifier?.hasPrefix("a11y-read-reply|") == true { return }
    if identifier?.hasPrefix("a11y-list-reply|") == true {
      // Give Flutter's normal callback priority. Never follow an old row
      // after a rapid swipe or a recycled accessibility element.
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { [weak self, weak element] in
        guard let row = element as? UIAccessibilityElement,
              UIAccessibility.isVoiceOverRunning,
              (UIAccessibility.focusedElement(using: .notificationVoiceOver) as? NSObject) === row,
              row.accessibilityIdentifier == identifier else { return }
        self?.accessibilityChannel?.invokeMethod("replyFocusCheck", arguments: uid)
      }
      return
    }
    accessibilityChannel?.invokeMethod("readingFocus", arguments: uid)
  }

  @MainActor
  private static func confirmBiliLink(_ link: String, revision: Int, key: String,
                                      result: @escaping FlutterResult, attempt: Int = 0) {
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
      let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        .first { $0.activationState == .foregroundActive }
      guard UIApplication.shared.applicationState == .active,
            let root = scene?.windows.first(where: { $0.isKeyWindow })?.rootViewController,
            root.viewIfLoaded?.window != nil, root.presentedViewController == nil,
            root.transitionCoordinator == nil else {
        if attempt < 19 {
          Self.confirmBiliLink(link, revision: revision, key: key, result: result, attempt: attempt + 1)
        } else {
          result(nil)
        }
        return
      }
      let url = URL(string: link)
      let alert = UIAlertController(title: "開啟剪貼簿中的 B 站連結？",
        message: (url?.host ?? "") + (url?.path ?? ""), preferredStyle: .alert)
      alert.addAction(UIAlertAction(title: "取消", style: .cancel) { _ in
        UserDefaults.standard.set(revision, forKey: key)
        result(nil)
      })
      alert.addAction(UIAlertAction(title: "開啟", style: .default) { _ in
        UserDefaults.standard.set(revision, forKey: key)
        result(["link": link, "confirmed": true])
      })
      root.present(alert, animated: true)
    }
  }

  override func accessibilityPerformMagicTap() -> Bool {
    guard let channel = accessibilityChannel else {
      return super.accessibilityPerformMagicTap()
    }

    channel.invokeMethod("magicTap", arguments: nil)
    return true
  }
}
