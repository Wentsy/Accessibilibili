# 影片頁無障礙穩定基準

2026-11-29，希希確認三指手勢與回饋的最終版本已通過 iPhone 實測。現階段穩定程式碼基準為 `6c2ab4c40fd926cb62d797b6c4ba022d405f417c`，實測完整編譯版號未提供。先前版本 2.1.7+6100（`102dab2`）的影片刷新及其他已驗證行為繼續列於下表。

| 使用情境 | 同步官方 PiliPlus 時要保留的行為 | 功能提交 |
| --- | --- | --- |
| 關閉 iOS 螢幕識別，開啟播放器彈幕 | VoiceOver 可逐條滑讀目前畫布上的文字。聚焦的彈幕飄出畫面後仍可讀到滑走，關閉彈幕會立即移除語意層。 | `f5c2f8d` |
| 網路不穩時開啟影片簡介 | 失敗或逾時後會自動重試兩次，分別等待 1 秒和 2 秒。最後仍失敗或影片沒有簡介文字時，操作列下方保留狀態提示，不再顯示重試按鈕。 | `92546be`、`102dab2` |
| 在影片簡介或推薦區用 VoiceOver 三指下滑 | 未到頂端時先往回翻一頁；剛翻到頂端不刷新，再下滑一次才刷新。空白或短到無法捲動時第一次即可刷新。簡介與已開啟的相關推薦一起重抓，不必退出影片，也不另設重試按鈕。 | `102dab2` |
| VoiceOver 三指左右滑切換影片標籤 | 簡介、評論及有顯示的播放列表標籤可來回切換。原生翻頁音效後朗讀已選定的標籤與位置。 | `4a6420e`、`176da73` |
| VoiceOver 三指上下滑普通翻頁 | 只播放 iOS 原生翻頁音效，避免方向或百分比公告打斷正在朗讀的項目。頂端／底端的明確刷新、載入更多及狀態提示仍保留。 | `176da73`、`6c2ab4c` |
| 在番劇簡介頂端三指下滑 | 使用番劇／課程資訊 API 重新取得簡介資料，完成或失敗時提供狀態提示。 | `176da73` |
| 左右滑讀簡介下方的推薦影片 | 卡片可依序滑讀、點兩下開啟。可見卡片維持原位，超出畫面才捲動內層列表。接近畫面邊界時，前後卡片仍可接續。 | `92546be`、`9b3e703` |
| 點開影片頁「更多選項」切換播放速度 | 第一項為「本片播放倍速，目前 X 倍」，位於保存到相簿前面。點兩下可彈出倍速清單選擇，VoiceOver 會朗讀當前速度；退出影片或切換分集後自動恢復原本速度。 | `8d556a6`、`0d5e012` |
| 開啟 VoiceOver 調整影片播放進度 | 「影片播放進度」固定在播放器頂端獨立一列，控制列展開或收起時維持相同位置，彈幕不遮擋。單指上滑快轉 10 秒、下滑倒轉 10 秒。底層播放器進度列排除重複語意。 | `9a0cccc` |
| 展開播放控制列檢視播放速度 | 播放控制列展開時，倍速按鈕依實際倍速朗讀一次（如「播放速度，目前 1.5 倍」），移除重複提示與未內插的程式碼字串。 | `f6ef6f8` |

## 上游合併對照

- **彈幕畫布依賴。** `pubspec.yaml` 和 `pubspec.lock` 指向本地 `packages/canvas_danmaku`，源自上游套件 `275046d`。升級套件時，一併移植 `danmaku_screen.dart` 的可見項目與清屏處理、特殊彈幕的繪製位置，以及 `danmaku_semantics.dart` 的穩定節點與 300 毫秒取樣。影片與直播分別在 `lib/pages/danmaku/view.dart`、`lib/pages/live_room/view.dart` 將語意層連到彈幕開關與透明度。直播聊天室本身另有訊息朗讀。
- **UGC 簡介。** `lib/pages/video/introduction/ugc/controller.dart` 負責每次請求的 10 秒上限、延遲重試，以及切換影片時捨棄舊回應。`ugc/view.dart` 的狀態列放在簡介展開區外；富文字沒有內容時改讀一般簡介文字。
- **相關推薦。** `lib/pages/video/view.dart` 的兩個推薦列表入口都設有 iOS 無障礙快取範圍（8 個螢幕高度）。`lib/pages/video/related/view.dart` 維護卡片鍵值、索引對應及閱讀識別碼；`lib/common/widgets/video_card/video_card_h.dart` 把識別碼交給 iOS 既有閱讀機制，取得焦點時使用 `nearestScrollableOnly` 與 `scrollOnlyWhenOutside`，失焦時取消待處理的捲動。上游若更換列表或改寫卡片，這三處要一起對照。
- **本片播放倍速。** `lib/plugin/pl_player/controller.dart` 提供 `setCurrentVideoSpeed` 與 `restoreVideoSpeed`，以 `_speedBeforeVideoOverride` 記住調整前倍速並在切換影片、離開頁面與重置播放器時自動恢復。`lib/pages/video/controller.dart` 負責在 `onClose`、`onReset` 時釋放；`lib/pages/video/view.dart` 的 `_videoMenuItems` 將「本片播放倍速」設為更多選項首項，彈出對話框供快速選擇。上游更新播放控制或選單時需一併對照。
- **固定頂端進度列與倍速按鈕朗讀。** `lib/pages/video/view.dart` 在頂端釘選標頭加入 VoiceOver 專用進度條（`_progressStripHeight` 與 `ProgressBar`），單指上下滑增減 10 秒；`lib/common/widgets/sliver/video_header.dart` 在計算 `scrollRatio` 時計入 `minExtent`，維持頁面縮小與滾動穩定。`lib/plugin/pl_player/widgets/bottom_control.dart` 在 iOS 平台上排除底層進度條的無障礙語意以避免重複。`lib/plugin/pl_player/view/view.dart` 修正底部控制列倍速按鈕的 tooltip 與 semanticsLabel，清除非預期之字串模板並確保只朗讀一次目前倍速。上游更新播放器控制列與標頭結構時需一併對照。
- **三指下滑重新整理。** `ios/Runner/SceneDelegate.swift` 與 `lib/common/a11y/voiceover_paged_scroll.dart` 負責原生翻頁與頂端回呼。同步共用列表時，對照 `lib/common/widgets/scroll_behavior.dart`、`lib/common/widgets/flutter/refresh_indicator.dart` 及 `lib/pages/common/common_controller.dart`。影片頁由 `lib/pages/video/view.dart` 的 `_refreshableIntro` 選用當前捲動區，`_refreshVideoIntro` 同步更新簡介及已開啟的推薦；須與簡介、推薦控制器一起對照。

- **三指左右切換及音效。** `lib/common/a11y/voiceover_tabs.dart`、`lib/common/widgets/scroll_physics.dart` 和影片頁 `buildTabBar` 共用選取控制器。iOS 的 `SceneDelegate.swift` 依語意祖先轉交三指動作；`ios_accessibility_actions.dart` 經 `AppDelegate.swift` 使用 `UIAccessibility.Notification.pageScrolled`。切換標籤附上選取名稱與位置，普通上下翻頁使用空公告觸發音效。刷新與載入更多的邊界回呼保留各自語音狀態。完整對照見[三指翻頁與刷新穩定基準](VOICEOVER_FEED_REFRESH.md)。

只看本輪三指手勢累積差異可用 `git diff 2477a58 6c2ab4c`。只看前一輪重新整理改動可用 `git diff 6586ab2 102dab2`；累積影片頁差異可用 `git diff 374eb10 102dab2`。
