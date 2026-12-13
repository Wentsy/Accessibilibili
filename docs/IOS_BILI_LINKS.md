# 在 iPhone 開啟 B 站分享連結

測試版內含 Safari 網頁延伸功能，需 iOS 15.4 以上。重簽 IPA 時保留並簽署 PlugIns/BiliSafari.appex，延伸功能的套件識別碼需以主程式的新識別碼加句點開頭。無需 App Group。

1. 安裝後到「設定 → App → Safari → 延伸功能 → 用 Accessibilibili 開啟」，啟用並允許存取 B 站網域。
2. 從備忘錄點開分享網址。若 Safari 要求確認，選「打開」。若仍停在網頁，使用頁首的「用 Accessibilibili 開啟」連結。選「留在網頁」可移除當頁提示。
3. 其他 App 若用自己的瀏覽器，先選「在 Safari 中打開」。若官方 App 已接手連結，Safari 延伸功能不會執行。

## 從分享選單使用捷徑

也可新增一個顯示於分享表單、接收 URL 和文字的捷徑。對「捷徑輸入」執行一次 URL 編碼，在「文字」動作輸入 `accessibilibili://open?url=` 並於其後插入編碼結果變數，最後執行「打開 URL」。每次處理一筆分享內容中的第一個支援網址。

## 編譯測試版

目前 `.github/workflows/build-ios.yml` 的測試分支為 `test/ios27-voiceover-fast`，推送時最後一筆提交訊息須含 `[ios-test]`。也可在 Actions 手動選擇來源分支執行 Build for iOS。

## 驗證

- 執行 `flutter test test/bili_link_test.dart`。確認打包後主程式內有 PlugIns/BiliSafari.appex、manifest.json、open.js。
- 分別在完全關閉、背景執行時測試 b23.tv、bili2233.cn 和桌面與手機版影片網址。確認分 P、時間戳、直播、番劇、動態和個人空間。未識別頁面使用內建網頁，短網址仍需網路。
- 確認 VoiceOver 可連結轉輪找到頁首連結，返回 Safari 不會無限重開。登入與付款頁面不應自動轉送。
