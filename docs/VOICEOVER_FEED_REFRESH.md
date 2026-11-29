# VoiceOver 三指翻頁、標籤切換與邊界載入穩定基準

## 2026-11-29 現行穩定規格

希希已在 iPhone 實測通過，確認 `6c2ab4c40fd926cb62d797b6c4ba022d405f417c` 為目前穩定基準，以提交識別實測版本。以下歷史實驗只作為查閱紀錄，現行規格以本節為準。

| 手勢情境 | 應保留的行為與回饋 |
| --- | --- |
| 三指左滑／右滑 | 切換當前層級的相鄰標籤。成功時有原生翻頁音效，朗讀選定名稱及標籤位置；在首末標籤提供邊界提示。 |
| 三指下滑，列表未到頂 | 往回翻一頁，只有原生音效。 |
| 三指上滑，列表未到底 | 往下一頁翻，只有原生音效。 |
| 已在頂端，再三指下滑 | 可刷新的資料頁重新取得資料，有刷新狀態回饋。 |
| 已在底端，再三指上滑 | 可分批載入的資料列表追加下一批，提供載入進行中、完成、失敗或沒有更多內容等回饋。 |
| 空白／不足一頁的資料列表 | 可直接觸發可用的邊界動作。 |
| 自動預載／評論連續閱讀 | 保留既有預載、語意節點與閱讀鏈；自動預載保持安靜。 |

一般上下翻頁只保留音效是使用者實測後的最終決定。方向提示實測後認為沒有必要，百分比提示則會打斷正在朗讀的項目，因此兩者都已移除。後續調整勿重新加入普通上下翻頁的語音公告；標籤選取及刷新／載入等明確操作仍應有語音回饋。

### 上游同步實作對照

- `ios/Runner/SceneDelegate.swift` 的 `VoiceOverFeedScrollBridge` 處理 iOS 上下及左右的 accessibilityScroll，沿語意祖先尋找 `a11y-tabs`、`a11y-feed-scroll|`、`a11y-refresh-scroll|` 等標記，保留評論原生捲動及 Read All 的既有處理。
- `lib/common/a11y/voiceover_tabs.dart` 的 `voiceOverTabs`、`voiceOverTabController`、`withVoiceOverTabs` 負責標籤選擇、名稱與位置公告。上游新增標籤頁應接入共用元件；既有首頁與主導航的自訂選取狀態分別在 `lib/pages/home/view.dart`、`lib/pages/main/view.dart`。
- `lib/common/a11y/ios_accessibility_actions.dart` 的 `notifyIosVoiceOverPageScrolled` 經 method channel 呼叫 `ios/Runner/AppDelegate.swift` 的原生 `UIAccessibility.post(notification: .pageScrolled, argument: ...)`，普通上下翻頁省略 announcement，並保留短時間去重。標籤與必要邊界提示可附文字。
- `lib/common/a11y/voiceover_paged_scroll.dart` 與 `lib/common/widgets/scroll_behavior.dart` 負責 viewport 翻頁、頂端／底端判斷及動作分派。普通翻頁完成呼叫 `notifyIosVoiceOverPageScrolled`；邊界透過 `voiceOverPageEdge` 呼叫實際動作。
- `lib/common/widgets/flutter/refresh_indicator.dart`、`VoiceOverRefreshScope` 與 `RefreshableScrollController` 接入刷新與載入回呼，包含短內容或空列表。共用 controller 入口為 `onVoiceOverRefresh` 和 `CommonListController.onA11yLoadMore`，特殊評論分頁沿用 `onA11yReplyLoadMore`。分頁請求應保留既有 isLoading／isEnd 判斷，有限清單無下一頁時提示結束，避免重複追加相同資料。
- 「收到的讚」使用 `CommonDataController` 而非 `CommonListController`，其 `lib/pages/msg_feed_top/like_me/controller.dart` 獨立實作 `onA11yLoadMore`，刷新時重設 cursor、cursorTime、isEnd；合併時連同 view 的回呼保留。
- 「我的」的共用 refreshIndicator 呼叫 `MineController.onRefresh`，各預覽區塊已移除原先的刷新按鈕。UP 主個人頁由 `lib/pages/member/view.dart` 提供刷新範圍，`member/controller.dart` 保留原所選 tab param。
- 影片簡介、推薦與番劇簡介的專用刷新入口，以及播放清單的載入對照，見[影片頁穩定基準](VIDEO_PAGE_BASELINE.md)及 `lib/pages/video/medialist/view.dart`。

### 功能提交

- `4a6420e`：三指左右切換標籤、「我的」移除刷新按鈕、UP 主頁刷新。
- `176da73`：標籤名稱及位置提示、共用列表邊界刷新／載入更多與原生音效。
- `31e0623`：「收到的讚」補上無障礙載入回呼，修正編譯及刷新後的分頁狀態。
- `bcb9069`、`6c2ab4c`：先移除上下方向朗讀，最終移除普通翻頁的百分比朗讀，保留音效。

上游合併後的驗收需包含影片、首頁、動態、「我的」、UP 主個人頁、觀看紀錄、收藏及訊息列表等；檢查左右切換提示、上下翻頁音效是否打斷當前朗讀，以及頂端／底端、空列表、失敗後可再次重試。使用者此次確認整體版本為穩定版，未提供逐頁驗收清單。

---

## 2026-09-10 歷史實作與驗證紀錄

2026-09-10：首頁推薦（Web／App）、動態各分頁、觀看紀錄各分類，沿用直播彈幕的
`VoiceOverPagedScroll` 邊界 callback。穩定基準不變，待 Hermes 編譯與使用者測試。

- 三指下滑：先往列表頂端翻頁；已在頂端再下滑，呼叫原有重新整理。
- 首頁重新取得推薦，保留使用者「保留上次推薦」設定；底端再三指上滑，取得並追加下一批推薦。
- 動態重新整理目前分頁並更新關注 UP 列表；底端沿用載入更多。
- 觀看紀錄重新整理目前分類，重設分頁游標；底端再上滑，以游標追加更早紀錄。
- 空列表或不足一頁也能觸發邊界操作；沒有更多紀錄時遵守既有 isEnd。
- 請求進行中不重設 page／offset／max／viewAt，避免連續手勢破壞下一頁游標。
- 初版未修改共用翻頁、原生橋接、Read All 或評論語意；後續橋接修正見下節。
  一般翻頁維持 160ms 動畫及原生回饋。

## 實機驗收

1. 三個頁面由中間三指下滑，應先翻頁；到頂端後再下滑才重新整理。
2. 已知關注作者有新動態時，在動態頂端重新整理，無須重啟 App 即可請求最新資料。
3. 首頁頂端刷新推薦；底端上滑追加推薦，原有影片與閱讀位置保留。Web／App 推薦皆測。
4. 觀看紀錄各分類底端上滑載入較早紀錄，直到沒有更多；頂端刷新後仍可繼續載入。
5. 空列表、不足一頁、請求中連續上下滑及失敗後重試均可操作。
6. 左右滑、雙指下滑連續朗讀、三指普通翻頁及底部首頁／動態／我的標籤仍正常。

本次環境未安裝 Flutter／Dart，未執行編譯或實機測試；提交前檢查 diff 與 callback／分頁路徑。

## 後續修正：三頁皆無法觸發刷新（待重新驗證）

使用者回報初版三頁均無法頂端下滑刷新，初版不得列為穩定基準。

前一修正曾推斷應反轉 `VoiceOverPagedScroll` 的上下語意對應；
使用者實機回報反轉後方向相反，該推斷撤回，方向修正見下節。
內層 `FlutterSemanticsScrollView`／捲動語意
可能先接收或在邊界拒絕動作，不能假設它會轉交外層 callback。

- 三頁以 `nativeFeedScroll: true` 明確啟用原生橋接及
  `a11y-feed-scroll|viewport` 標記，其他頁面保持原有行為。
- `VoiceOverFeedScrollBridge` 僅轉交標記下的 iOS `.up`／`.down`，
  經 semantic parent 找到外層後呼叫 Flutter 原有動作分派。
- 同時處理 `SemanticsObject` 與獨立的 `FlutterSemanticsScrollView`；
  不修改全域 UIScrollView，也不接管 `.next`／`.previous`、焦點、觸摸或閱讀鏈。
- 明確的刷新／載入操作朗讀開始、完成、失敗、忙碌、沒有更多內容。
  自動預載保持安靜；保留舊推薦的網路失敗仍須朗讀失敗。
- `CommonListController` 以 finally 釋放請求鎖，避免例外後永遠卡住。
- 新增 `voiceover_feed_scroll_test.dart` 與 `feed_refresh_feedback_test.dart`。
  此環境仍無 Flutter／Dart／iOS SDK，測試尚未執行，需 Hermes 執行後編譯。

除前述清單外，驗收需確認：一般上下翻頁方向正常；頂端額外下滑會朗讀
「正在重新整理」並真正請求資料；斷網刷新報失敗後恢復網路可重試；
空列表仍可刷新；評論 Read All、直播彈幕與播放器控制不受影響。

## 方向回復（待實機確認）

依使用者實機回報，撤回只對三個 feed 啟用的方向反轉，恢復元件原有
`onScrollUp -> forward: true`、`onScrollDown -> forward: false`。
`nativeFeedScroll` 現在只負責原生橋接標記，不再改變方向。
首頁推薦、動態、觀看紀錄都使用這個元件，因此同時修正；其他頁面方向未變。

使用者操作規格：三指下滑往回／往頂端翻，到頂端再下滑重新整理；
三指上滑往下一頁翻，到底端再上滑載入更多。刷新朗讀及原生橋接保持不變。
同步調整 Dart 語意動作測試，但語意測試不能代替 iPhone 實際手勢驗證。
