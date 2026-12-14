# Accessibilibili 上游同步與無障礙維護指南

這份文件是給未來同步 PiliPlus 官方版本時使用的維護手冊。目標不是記錄所有功能，而是確保上游更新後，Accessibilibili 已經實機驗證過的 VoiceOver 行為不會被不小心覆蓋。

上游專案：`bggRGjQaUbCoE/PiliPlus`

本 fork：`Wentsy/Accessibilibili`

## 版本基準

目前採用 [2.2.1+6141（編譯 #211）穩定版](CURRENT_ACCESSIBILITY_BASELINE.md)。以下保留歷次驗證紀錄。

## 2026-11-05：歷史基準（評論連續朗讀）

- main 合併提交：`66af9a7f47ebe9357b3037aab261410d7d5d086e`（PR #5）。
- 使用者確認的功能提交：`bce82730dcfbe2d89b46f0d976af0a663e32be48`。
- 實機環境：iOS 18.7.8、iPhone VoiceOver。使用者確認目前已非常穩定，基本不會自行停止，指定作為後續開發與 PiliPlus 官方版同步的穩定基準。
- 驗證範圍是本輪評論連續朗讀改善；不表示所有歷史功能已在同一天重新完整驗證。偶發停止的確切原因仍未證實，不能直接判定全是網路問題。
- 基準以 commit 識別，不填寫推算的 App／CI build 號；實際編譯版本由 OC 處理。
- 先前各專項已確認的行為繼續保留；評論連續朗讀的現行實作以 [專項基準](comment-read-all-current-baseline.md) 為準，歷史實驗文件不得覆蓋這份現行規格。

### 先前專項與歷史驗證紀錄

- **目前 Passport／私信整合實測基準：`9a1b241b8e2ec2d619801e6e139dc0974d51b72e`**（2026-11-03，CI IPA `2.1.7+6047`；來源版本標記 `2.1.7+6033`）。
  - 已納入帳號來源感知的 REST／gRPC identity、私信頭像／整列開啟對話、重複簽名與登入裝置識別修正，以及 Passport 憑證自動刷新。
  - 未來同步 PiliPlus 時，優先保留 `lib/utils/accounts/`、`lib/utils/passport_refresh.dart`、`lib/utils/client_identity.dart`、`lib/utils/app_sign.dart` 與私信入口的帳號來源邏輯；不要用上游單一 Android HD identity 覆蓋。
  - 這是目前可回退與繼續測試的整合基準；完整 VoiceOver 專項仍以本文件下列基準與 `CURRENT_ACCESSIBILITY_BASELINE.md` 的實機清單為準。

- **目前已知完整實機驗證過的無障礙基準：`ffa4a3711a2a3ca4a09cf79fa3f064d94940092c`**（2026-09-23，2.1.3+5722）
  - 在 5715 固定線路緩衝版基底之上一併驗證通過：一般影片開播網路類型確認與取得影片網址並行、直播重連去重（同時只允許一個重連、恢復／暫停／換台取消舊重試、緩衝耗盡約補 2 秒續播）、直播貼圖焦點穩定、彈幕輸入框改用 iOS 原生編輯器（表情朗讀名稱）、外層評論頂端三指下滑重新整理／底端三指上滑載入更多、直播彈幕列表頂端下滑刷新／底端上滑更新到最新。
  - 未來同步上游時，這批直播重連與緩衝、外層評論與直播彈幕三指手勢、直播貼圖焦點、彈幕 iOS 原生編輯器行為都不可回退。

- **目前已知完整實機驗證過的無障礙基準：`fc8a520ce92833c19b43741c387a9cb45e5889ec`**（2026-09-11）
  - 包含既有低延遲三指翻頁、VoiceOver 原生翻頁回饋、主導航、評論與樓中樓、影片／評論時間、UP 頁、觀看紀錄、稍後再看等功能。
  - 另外包含 2026-09-04 完成實機驗證的 **iOS 原生富文字評論編輯器**：真正 `UITextView + NSTextAttachment`、圖片表情逐字朗讀、一張貼圖一個 selection slot、表情面板後鍵盤恢復、有貼圖時雙擊跳開頭／結尾、插入點位置公告、貼圖一次 Backspace 刪除及穩定刪除旁白。
  - 2026-09-07 實機驗證完成：影片外層、樓中樓、動態評論的 **Read All 自動跨頁**；普通 VoiceOver 左右滑跨頁；評論／回覆按鈕 direct-touch；樓中樓底部不穿到外層；以及回滑時統計／排序列不插入回覆之間。
  - 2026-09-08 實機驗證完成：動態投票選項、圖片投票、投票比例與匿名選項可由 VoiceOver 獨立朗讀、選取與取消選取，且不重複朗讀裝飾性圖示／比例。
  - 2026-09-08 實機驗證完成：iOS 影片背景播放可跨主畫面與鎖屏持續；桌面及鎖屏的 VoiceOver Magic Tap 可播放／暫停；回到 App 後影片音訊不影響 VoiceOver 正常朗讀。
  - 2026-09-10 實機驗證完成：首頁推薦、動態、觀看紀錄的三指邊界刷新／載入更多，以及刷新與載入狀態朗讀。方向固定為三指下滑往回翻、頂端再下滑刷新；三指上滑往下一頁、底端再上滑載入更多。
  - 2026-09-11 實機驗證完成：大量評論及樓中樓連續閱讀可跨多次分頁讀到底；載入邊界不再卡住，不需先往左退再往右滑；修復套用至所有評論入口。無新增重試按鈕，保留真正結尾停止與 VoiceOver 焦點位置。
  - 2026-09-11 實機驗證完成：原生評論最後一則查找效能優化後，左右滑評論比 5669 順暢，採用 `fc8a520` 作為目前穩定基準。
- 舊的歷史完整基準：`f31c65e34cd5c05b6d5c3c9f020ed3450656fe2e`。
- 建立本文件早期版本時的程式快照：`3d86e42e9bca40491ba0813514fb6cfae7ebd79b`。

每當新版本完成 VoiceOver 實機驗證，應更新這一節的「目前已知完整實機驗證過的無障礙基準」。

固定底部發表列是後續待驗證布局，詳見 `docs/COMPOSER_DOCK.md`；手機測試通過前，
不應把它描述為已完成實機驗證的基準。

iOS 富文字／圖片表情專項規格另見：

```text
docs/IOS_RICH_TEXT_VOICEOVER_BASELINE.md
```

## 最重要的原則

### 開發交付前的編譯檢查（2026-09-11 補充）

- 新增 Dart 檔案須逐一核對所用符號的直接 import／實際 export，不能
  假設 `flutter/material.dart` 包含所有無障礙型別。使用
  `OrdinalSortKey` 時明確匯入 `package:flutter/semantics.dart`。
- 對照專案及 Hermes 使用的 Flutter／Dart SDK，確認建構子、`const`
  和 API 可用性。不要為了消除一個 const 診斷，未查明符號解析就
  全面移除其他檔案已驗證的 const。
- 有相容 SDK 與依賴時，交付 IPA 打包前先跑 `flutter analyze` 和
  受影響的 `flutter test`，優先攔截缺少 import、型別及常量錯誤。
- Tree-sitter、括號／語法解析、`git diff --check` 都不檢查 Dart
  符號解析、型別或常量有效性，不能稱為編譯檢查通過。
- 缺少 SDK 時仍須人工核對 import 與已用 API，交付明確列出
  「未執行 analyzer／測試／編譯」，不可把缺少環境當成免審查理由。
- 接獲 Hermes 編譯修正，核對實際分支差異、保留原修復提交後合回
  main；編譯成功不等於 VoiceOver 實機通過，穩定基準須另等使用者確認。

本次教訓：`84d046b` 的 `reply_pagination.dart` 遺漏 `OrdinalSortKey`
匯入，且 const 呼叫報編譯錯誤。Hermes 在 `a2f7b64` 補上 import 並
去除該 const，使用者轉述 +5669 已編譯成功。兩項修正完整保留，
不推論所有 SDK 的 OrdinalSortKey 都不支援 const。

**不要把 PiliPlus 官方更新直接覆蓋到 `main`。**

官方更新應先進入獨立測試分支，例如：

```text
upstream-sync/2026-09-xx
```

在測試分支完成合併、編譯與 VoiceOver 實機驗證後，再合回 `main`。即使官方版本發生大型重構，現在可用的穩定版仍要能隨時回退。

## 建議同步流程

```bash
git checkout main
git pull origin main

git remote add upstream https://github.com/bggRGjQaUbCoE/PiliPlus.git  # 第一次才需要
git fetch upstream

git checkout -b upstream-sync/YYYY-MM-DD
git merge upstream/main
```

發生 conflict 時，不要整批選擇「接受上游版本」。先理解上游變更，再依本文件及各專項基準把 Accessibilibili 的無障礙意圖移植回新結構。

完成 conflict 後：

1. 靜態檢查／編譯檢查。
2. 交給 Hermes 打包 IPA。
3. 用 VoiceOver 實機跑快速驗收清單與受影響專項文件。
4. 全部通過後才合回 `main`。

建議保留 merge commit，不要為了歷史漂亮而強制重寫已發布的穩定歷史。

## 高風險核心區域

### 1. VoiceOver 捲動、焦點與翻頁

核心目錄：

```text
lib/common/a11y/
```

尤其注意：

```text
lib/common/a11y/a11y_focus_scroll.dart
lib/common/a11y/voiceover_paged_scroll.dart
lib/common/a11y/ios_accessibility_actions.dart
lib/common/a11y/reply_semantics.dart
lib/common/widgets/scroll_physics.dart
```

需要保留：

- VoiceOver 左右滑動焦點時，實際 viewport 跟著移動。
- 分頁 append/rebuild 不因焦點恢復跳回第一項。
- 三指上下翻頁真的移動畫面，不只是移 semantics focus。
- 首頁推薦、動態、觀看紀錄的方向固定：三指下滑向列表頂端，頂端再次下滑重新整理；三指上滑向列表底端，底端再次上滑載入更多。不要用相反的語意映射。
- 主翻頁動畫維持約 `160ms` 的快速體感。
- fallback 原生翻頁回饋等待約 `120ms`，不要退回較長舊延遲。
- 翻頁完成後通知 iOS `UIAccessibility.Notification.pageScrolled`。
- 原生翻頁提示有短時間去重，避免同一手勢重複兩次。
- 路由 push/pop 不讓舊焦點把前一頁拉回頂部。

上游若重寫 ScrollView、ScrollPhysics、Sliver、ListView、GridView 或 semantics，這一區必須優先重新測試。

### 2. iOS 原生無障礙橋接與富文字編輯器

這一區現在是最高風險之一。

重點檔案：

```text
ios/Runner/AppDelegate.swift
lib/common/a11y/ios_accessibility_actions.dart
lib/common/widgets/flutter/text_field/ios_native_rich_text_field.dart
lib/common/widgets/flutter/text_field/controller.dart
lib/pages/video/reply_new/view.dart
```

需要保留：

- VoiceOver Magic Tap 播放／暫停橋接。
- Flutter → iOS 的 `pageScrolled` 原生通知。
- 不用自製音效取代 VoiceOver 原生翻頁回饋。
- iOS 評論／回覆富文字輸入欄位使用真正的 native `UITextView`。
- inline 圖片表情使用真正的 `NSTextAttachment`，不是只在 Flutter semantics 模擬。
- attachment `accessibilityLabel` 保留可理解 token，例如 `[doge]`、`[笑哭]`。
- **一張圖片表情永遠只佔一個 UTF-16 編輯槽**；目前 underlying buffer 使用一個 U+FFFC。
- Dart `RichTextEditingController` 繼續保存 raw token，發表時不能把 U+FFFC 當最終內容送出。
- native selection 與 Dart selection 維持一對一，不重新建立多字元 token offset mapping。
- 表情面板開啟造成 read-only 後，VoiceOver 回欄位雙擊可以切回鍵盤並繼續輸入。
- FocusNode 可能原本就保持 focus；native 解除 read-only 後仍需在正確時機 `becomeFirstResponder()`。
- VoiceOver activation 可能落在 `NSTextAttachment` 而不是 `UITextView`；attachment activation 必須能轉發既有操作。
- 有貼圖時，雙擊仍可快速在文字開頭／結尾切換，並在 attachment 路徑明確朗讀「插入點在開頭／結尾」。
- 貼圖一次 Backspace 整顆刪除，仍走原生 `deleteBackward → TextEditingDeltaDeletion → syncRichText()`。
- 只有 attachment 刪除時才補穩定 VoiceOver 回饋，例如「刪除 [doge]」；普通字元刪除不得被自訂旁白接管。

完整行為與已知失敗方案必須參照：

```text
docs/IOS_RICH_TEXT_VOICEOVER_BASELINE.md
```

#### 不可回退的技術判斷

以下方案已經過實機測試，不能當成目前 native rich editor 的等價替代：

- 單純把 U+FFFC 換成一般 Unicode 字元。
- Dart character cursor callback + announcement。
- hook `textInRange:`。
- 只改 `accessibilityAttributedValue`。
- `NSAccessibilityCustomTextAttribute`。
- 對 private `FlutterTextInputView` 假造 `attributedText`。
- 不真正參與編輯的 accessibility mirror `UITextView`。

目前成功的核心不是「騙 VoiceOver 這是 attachment」，而是讓 focused editor 本身真的使用 UIKit rich-text system。

### 3. 主導航

重點檔案：

```text
lib/pages/main/view.dart
lib/pages/main/controller.dart
```

主頁內容以目前選取 index 作為單一來源，使用 `IndexedStack` 保持底部導航選中狀態與實際畫面一致。

如果上游重新導入 `PageView` / `TabBarView`，要確認不會再次出現「底部選中已變，但內容仍停在首頁」。

### 4. 評論與樓中樓

需要保留：

- 主評論與樓中樓可以 VoiceOver 左右連續瀏覽。
- 三指翻頁正常。
- 載入更多後不跳回第一則。
- 展開樓中樓後，底部可找到「發表回覆」。
- VoiceOver 模式不出現重複浮動「發表回覆」。
- 關閉樓中樓後，主評論區「發表評論」恢復。
- 回覆樓層與回覆特定使用者的語意不可混淆。
- 評論時間放在整則旁白最後。
- 外層、樓中樓、動態評論的 **Read All** 可越過目前已建立的評論，自動翻到下一頁；普通左右滑仍完全由 Flutter 正常處理。
- 目前 iOS VoiceOver 評論使用 `a11y-list-reply|...`，不走舊 `a11y-read-reply|...` 的 `VoiceOverReplyReadingBridge` 閱讀鏈。保留原生優先捲動、真實 scroll metrics 與穩定分批語意結構，詳見 `comment-read-all-current-baseline.md`；不要把歷史強制翻頁方案重新當成現行規格。
- `VoiceOverComposerTouchBridge` 只服務 `a11y-touch-only|publish-comment` 與 `a11y-touch-only|publish-reply`：線性左右滑不應碰到浮動按鈕，但觸摸探索按鈕實際 frame 內必須能朗讀並雙擊。它同時處理 FlutterView 與原生 `FlutterSemanticsScrollView`；後者是獨立 `UIScrollView`，不能只修改背後 `SemanticsObject`。
- 樓中樓／對話以 `MiniScaffold.showBottomSheet(excludeBodySemantics: true)` 開啟時，底下外層語意必須排除到面板關閉；widget 仍保持掛載，關閉後恢復。否則「沒有更多」後會穿到外層評論。
- iOS VoiceOver 模式下，樓中樓「相關回覆／按時間／按熱度」隨內容捲走；其他情況可吸頂。每頁持續可見的 pinned header 會在回滑時插入回覆閱讀鏈。
- 主評論「發表評論」、樓中樓「發表回覆」都要在列表仍可翻頁時實測觸摸探索；不可因此破壞 Read All、三指翻頁或普通左右滑。

共用評論語義：

```text
lib/common/a11y/reply_semantics.dart
```

### 5. 影片卡與日期朗讀

重點檔案／區域：

```text
lib/common/widgets/video_card/video_card_v.dart
lib/common/widgets/video_card/video_card_h.dart
lib/pages/member_video/widgets/video_card_h_member_video.dart
lib/pages/history/widgets/item.dart
lib/pages/later/widgets/video_card_h_later.dart
lib/models_new/later/list.dart
lib/utils/date_utils.dart
```

旁白原則：

- 主要資訊先念，時間放最後。
- 固定日期自然中文，例如 `9月2日發佈`、`9月2日評論`。
- 較近期保留相對時間，例如 `3小時前發佈`、`20分鐘前評論`。
- UP 個人頁有時間就念，沒有就略過。
- App 推薦端沒有原生 `pubdate` 時，可背景補影片詳情但不阻塞首屏。
- 觀看紀錄用觀看時間：`9月2日看過`。
- 稍後再看使用 `add_at`，不是影片 `pubdate`：例如 `3小時前再看`、`9月2日再看`。
- 不把影片發布日誤當成加入稍後再看的日期。

### 6. 分頁列表

高風險類型包括：

- 首頁推薦
- App 推薦
- UP 個人影片列表
- 搜尋／一般橫向影片列表
- 主評論
- 樓中樓
- 相關影片

上游修改 controller `refresh()`、`addAll()`、列表 identity、key、預載距離、reload flag 或 ScrollPhysics 時，要優先檢查：

- 左右滑到列表邊界後「咚」一聲不能繼續。
- 載入下一頁後焦點跳回第一項。
- 畫面停在原地但旁白焦點跑到畫面外。
- 三指翻頁正常，但左右滑無法建立下一批 semantics node。

## 上游 conflict 處理原則

1. 先理解上游為什麼改，不直接保留舊檔整份覆蓋。
2. 保留上游 bug fix、新 API 與資料模型變更。
3. 再把 Accessibilibili 的無障礙「意圖」重新套入新結構。
4. 不只追求能編譯；VoiceOver semantics、focus、viewport、native text interaction 與實機行為才是驗收標準。
5. 已經穩定的機制沒有具體理由不要順手重構。

如果上游把某個 widget 完全重寫，通常應把無障礙行為移植到新 widget，而不是把舊 widget 整份硬塞回去。

但 iOS 富文字編輯器要特別注意：若新結構重新退回 plain Flutter text input，必須先證明 Character rotor 仍能逐張朗讀 inline attachment；否則視為 regression，不可只因程式較簡單就接受。

## 更新後 VoiceOver 快速驗收清單

同步官方版本後，至少跑以下項目：

- [ ] App 正常啟動、登入狀態正常、首頁有資料。
- [ ] 底部首頁／動態／我的導航切換時，選中狀態與內容一致。
- [ ] 首頁影片 VoiceOver 左右滑逐卡連續閱讀，實際畫面跟著焦點移動。
- [ ] 首頁／動態／觀看紀錄：三指下滑往回翻，頂端再下滑刷新；三指上滑往下一頁，底端再上滑載入更多，方向不能反。
- [ ] 上述刷新／載入操作會朗讀進行中、完成／失敗或沒有更多內容。
- [ ] 翻頁或自動載入更多後不跳回第一項。
- [ ] Web 推薦影片可朗讀發布時間。
- [ ] App 推薦可取得時間時朗讀發布時間，首屏不被補抓阻塞。
- [ ] UP 個人頁影片可朗讀發布時間。
- [ ] 主評論可連續瀏覽、翻頁、點讚／點踩，時間朗讀正常。
- [ ] 展開樓中樓後可找到「發表回覆」。
- [ ] 關閉樓中樓後主評論「發表評論」重新出現。
- [ ] 樓中樓左右瀏覽不觸礁、不突然跳回第一則。
- [ ] 影片外層、樓中樓、動態評論各用 Read All 連讀跨至少兩頁；前向與回滑回覆順序皆正確。
- [ ] 樓中樓到底後繼續右滑不會穿到外層；關閉後外層語意恢復。
- [ ] 樓中樓回滑跨頁時，「相關回覆共…條／按時間／按熱度」不插入兩則回覆之間；回到頂部仍可切換排序。
- [ ] 評論列表尚可翻頁時，觸摸探索能找到「發表評論」；樓中樓同樣找到「發表回覆」，雙擊開啟正確編輯器。
- [ ] 觀看紀錄最後朗讀正確「…看過」時間。
- [ ] 稍後再看使用 `add_at` 朗讀「…再看」，沒有拿 `pubdate` 冒充。
- [ ] 播放器 VoiceOver 進度調整正常。
- [ ] VoiceOver 正在朗讀時開始播放影片，朗讀不被截斷；暫停、離開播放器也不造成不必要的音訊切換。
- [ ] VoiceOver Magic Tap 能播放／暫停。
- [ ] 背景播放開啟時，回主畫面與鎖屏各等待至少 30 秒，播放與進度持續。
- [ ] 在主畫面與鎖屏以 VoiceOver 雙指雙擊各做一次「暫停 → 恢復」；回 App 後朗讀正常、不吞字。
- [ ] 在 App 前景先暫停，再回主畫面與鎖屏；兩處 VoiceOver 雙指雙擊都能恢復播放。
- [ ] 動態卡片的「造訪使用者」可開啟該動態作者的 UP 主頁，不出現空白頁。
- [ ] 動態投票每個文字／圖片選項各只是一個焦點，朗讀選項文字、選取狀態、百分比與選擇／取消提示；雙擊可切換。
- [ ] 建立投票頁的「顯示投票比例」與「匿名投票」朗讀 checked 狀態且可雙擊切換；選項計數不重複前綴。
- [ ] 從影片、UP 頁、評論等頁面返回時焦點／viewport 不突然跳頂。

### iOS 富文字圖片表情必測

- [ ] 輸入「好耶」，插入 `[doge]`，再輸入「啊」，再插入 `[笑哭]`。
- [ ] 外層輸入欄位可朗讀帶名稱的完整內容。
- [ ] VoiceOver 轉輪切「字元」後，可逐格走過「好 → 耶 → [doge] → 啊 → [笑哭]」。
- [ ] 一張貼圖只佔一個插入位置。
- [ ] 表情面板開啟後，回輸入欄位雙擊能重新展開鍵盤並繼續打字。
- [ ] 有貼圖時雙擊仍可快速在文字開頭／結尾切換。
- [ ] attachment 路徑跳轉後朗讀「插入點在開頭／結尾」。
- [ ] 一次 Backspace 只刪一張貼圖。
- [ ] 刪貼圖穩定朗讀「刪除 [名稱]」，不亂念輸入第一個字或鍵盤推薦內容。
- [ ] 普通字元刪除仍使用使用者自己的 VoiceOver 輸入回饋設定。
- [ ] 發表後 server token 正常，不會送出裸 U+FFFC。

任何一項失敗，都不要急著合回 `main`。

## 推薦的分支策略

```text
main
  └─ 已驗證、可日常使用版本

upstream-sync/YYYY-MM-DD
  └─ 合入 PiliPlus 官方最新版、處理 conflict、交 Hermes 打包、實機測試
```

日後大版本同步前可建立保險 tag，例如：

```text
stable-2026-09-accessibility
```

目前正式穩定點：

```text
a30dbbe67c37553e89c3d9e05eda97640df1819a
```

日常只保留 `main`。實驗、archive 與已合併的 `upstream-sync/*` 分支完成驗收後刪除；Git commit 歷史與穩定 tag 已足夠回溯，避免未知用途分支被誤當成基準。

## 給 Hermes／未來維護者的短版指令

> 同步 PiliPlus 上游時，先從 Accessibilibili `main` 建立獨立 `upstream-sync` 分支，再合入 `bggRGjQaUbCoE/PiliPlus:main`。不要直接覆蓋本 fork 的無障礙檔案。發生 conflict 時保留上游新功能，同時重新套回 VoiceOver semantics、焦點／viewport 同步、低延遲三指翻頁、iOS `pageScrolled`、日期朗讀、評論／樓中樓，以及原生 `UITextView + NSTextAttachment` 富文字基準。評論還要保留 Read All 跨頁、普通左右滑、外層與樓中樓 direct-touch 發表按鈕、浮層語意隔離，以及 iOS VoiceOver 的樓中樓排序列隨內容捲走。動態投票必須保留選項／圖片投票的單一 Semantics 節點、selected/checked 狀態、百分比值與共用選取 callback。iOS 播放器必須保留 App-owned AVAudioSession、前景 mixWithOthers、背景 primary playback、`audiounit-skip-session-management=yes`、被動音量觀察與 `MediaAction.playPause`；詳見 `docs/IOS_BACKGROUND_AUDIO.md`。圖片表情必須維持一張一個 UTF-16 slot、Character rotor 可朗讀 `[doge]` 等名稱、表情面板後可恢復鍵盤、有貼圖時可雙擊跳頭尾、一次 Backspace 刪一張且刪除旁白穩定。編譯後必須跑本文件與 `docs/IOS_RICH_TEXT_VOICEOVER_BASELINE.md` 的 VoiceOver 實機清單，全部通過才合回 `main`。

---

這份文件應隨 Accessibilibili 的穩定功能演進一起更新。它的用途不是阻止上游更新，而是讓更新可以安全進來，而不用每次重新發明一次已經解決過的無障礙問題。

## 貼圖／表情的 VoiceOver 維護規則

### 選擇面板／Grid

- 貼圖不能只暴露圖片本身；每張可插入貼圖都應是一個穩定 VoiceOver 語義節點。
- 優先使用 emoji／alias／文字名稱；沒有名稱至少朗讀「貼圖」。
- 貼圖入口、Grid viewport、分類 Tab 與插入／送出 callback 的規則依 `docs/VOICEOVER_SEMANTICS_BASELINE.md`。

### focused editor 內的 inline 圖片表情

這和「表情選擇面板」是不同問題，不可混為一談。

- focused editor 的 inline 圖片表情必須使用 iOS native rich-text 基準。
- 不要用選擇面板的 Flutter `Semantics(label:)` 思路取代真正的 `NSTextAttachment`。
- 一張 attachment 一個 UTF-16 slot。
- Character rotor 必須取得名稱。
- selection、鍵盤恢復、邊界跳轉與 Backspace 必須一起驗收。

完整規格：`docs/IOS_RICH_TEXT_VOICEOVER_BASELINE.md`。
