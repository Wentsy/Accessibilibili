# 播放器彈幕、影片簡介與相關推薦穩定基準

2026-11-28，希希回報三項改動均已通過 iPhone 實測。程式碼基準為 `9b3e7034ebcb54ff3754c317f646e216e654d9e7`。本輪從 `2.1.7+6085` 開始開發，後續依提交識別實測版本。

| 使用情境 | 同步官方 PiliPlus 時要保留的行為 | 功能提交 |
| --- | --- | --- |
| 關閉 iOS 螢幕識別，開啟播放器彈幕 | VoiceOver 可逐條滑讀目前畫布上的文字。聚焦的彈幕飄出畫面後仍可讀到滑走，關閉彈幕會立即移除語意層。 | `f5c2f8d` |
| 網路不穩時開啟影片簡介 | 失敗或逾時後會自動重試兩次，分別等待 1 秒和 2 秒。最後仍失敗或影片沒有簡介文字時，操作列下方可找到狀態和「重新載入簡介」，收合時也可操作。 | `92546be` |
| 左右滑讀簡介下方的推薦影片 | 卡片可依序滑讀、點兩下開啟。可見卡片維持原位，超出畫面才捲動內層列表。接近畫面邊界時，前後卡片仍可接續。 | `92546be`、`9b3e703` |

## 上游合併對照

- **彈幕畫布依賴。** `pubspec.yaml` 和 `pubspec.lock` 指向本地 `packages/canvas_danmaku`，源自上游套件 `275046d`。升級套件時，一併移植 `danmaku_screen.dart` 的可見項目與清屏處理、特殊彈幕的繪製位置，以及 `danmaku_semantics.dart` 的穩定節點與 300 毫秒取樣。影片與直播分別在 `lib/pages/danmaku/view.dart`、`lib/pages/live_room/view.dart` 將語意層連到彈幕開關與透明度。直播聊天室本身另有訊息朗讀。
- **UGC 簡介。** `lib/pages/video/introduction/ugc/controller.dart` 負責每次請求的 10 秒上限、延遲重試，以及切換影片時捨棄舊回應。`ugc/view.dart` 的狀態列放在簡介展開區外；富文字沒有內容時改讀一般簡介文字。
- **相關推薦。** `lib/pages/video/view.dart` 的兩個推薦列表入口都設有 iOS 無障礙快取範圍（8 個螢幕高度）。`lib/pages/video/related/view.dart` 維護卡片鍵值、索引對應及閱讀識別碼；`lib/common/widgets/video_card/video_card_h.dart` 把識別碼交給 iOS 既有閱讀機制，取得焦點時使用 `nearestScrollableOnly` 與 `scrollOnlyWhenOutside`，失焦時取消待處理的捲動。上游若更換列表或改寫卡片，這三處要一起對照。

查看本輪相對於上一穩定主線的完整程式差異，可使用 `git diff 374eb10 9b3e703`。
