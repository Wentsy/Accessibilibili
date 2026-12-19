#!/bin/sh
# Run on macOS with the Swift toolchain. Use the production implementation
# without importing UIKit, Vision or Flutter.
set -eu
cd "$(dirname "$0")/.."
{
  echo 'import Foundation'
  sed -n '/^private struct CaptionWindow {$/,/^}$/p' ios/Runner/AppDelegate.swift
  cat <<'SWIFT'
func sample(_ ranges: [Range<Int>], level: UInt8 = 6) -> Data {
  var ink = Data(count: 448)
  for span in ranges {
    for i in span { ink[i] = level }
  }
  return ink
}
func check() {
  let center = CGRect(x: 0.36, y: 0.1, width: 0.28, height: 0.14)
  let edge = CGRect(x: 0.06, y: 0.09, width: 0.24, height: 0.11)
  precondition(CaptionWindow.sideMessage(edge, text: "Viewer: hello", beside: center))
  precondition(!CaptionWindow.sideMessage(edge, text: "Lauren:", beside: center, stacked: true))
  precondition(!CaptionWindow.sideMessage(edge, text: "Game Pass", beside: center))
  precondition(CaptionWindow.sideMessage(edge, text: "continued message", beside: center, stacked: true))
  precondition(CaptionWindow.smallControl(CGRect(x: 0.7, y: 0.1, width: 0.1, height: 0.07), beside: center))
  precondition(!CaptionWindow.smallControl(edge, beside: center))
  let previous = sample([144..<280])
  precondition(!CaptionWindow.changed(previous, previous))
  precondition(!CaptionWindow.changed(previous, sample([144..<288])))
  precondition(CaptionWindow.changed(previous, sample([184..<328])))
  precondition(!CaptionWindow.changed(previous, Data(count: 448)))
  precondition(!CaptionWindow.changed(previous, sample([0..<448], level: 24)))

  var bright = [UInt32](repeating: 0, count: 56)
  for i in 21..<34 { bright[i] = 0xffff }
  var visible = bright
  precondition(!CaptionWindow.layered(bright, visible))
  for i in 16..<21 { visible[i] = 0x3f }
  precondition(!CaptionWindow.layered(bright, visible))
  for i in 34..<38 { visible[i] = 0x7f }
  precondition(CaptionWindow.layered(bright, visible))
  for i in 34..<38 { visible[i] = 0xffff }
  precondition(!CaptionWindow.layered(bright, visible))
  let short = CaptionWindow.fit(sample([192..<256]), generous: false)!
  let long = CaptionWindow.fit(sample([96..<352]), generous: false)!
  let padded = CaptionWindow.fit(sample([192..<256]), generous: true)!
  precondition(short.left > long.left && short.right < long.right)
  precondition(padded.left < short.left && padded.right > short.right)
  let shifted = CaptionWindow.fit(sample([240..<336]), generous: false)!
  precondition(shifted.left + shifted.right > 1.1)
  let mixed = CaptionWindow.fit(sample([104..<160, 184..<344]), generous: false)!
  precondition(mixed.left < 136.0/512 && mixed.right > 376.0/512)
  for invalid in [Data(), Data(count: 448), sample([0..<256]),
                  sample([16..<64, 192..<248]), sample([128..<320], level: 24),
                  sample([160..<288], level: 1), sample([8..<48])] {
    precondition(CaptionWindow.fit(invalid, generous: false) == nil)
  }
}
check()
SWIFT
} | swift -
