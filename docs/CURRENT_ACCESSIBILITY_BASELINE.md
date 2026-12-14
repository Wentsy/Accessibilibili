# Accessibilibili 目前無障礙穩定基準

這份文件記錄目前已由 iPhone VoiceOver 實機驗證通過、可作為後續開發與同步 Pili Plus 上游版本時的回歸判定基準。

## 2026-12-14　2.2.1+6141（編譯 #211）目前穩定版

以 [第 211 次 iOS 編譯](https://github.com/Wentsy/Accessibilibili/actions/runs/49184262403)的[程式碼 `f54db80133c1f331d1c25fc311d4a9821a1365b6`](https://github.com/Wentsy/Accessibilibili/commit/f54db80133c1f331d1c25fc311d4a9821a1365b6) 為準。此版與上一個穩定版的 IPA 檔名相同，請以編譯編號和提交碼區分。

- 希希實機測試後確認操作順暢許多，同意將此版設為穩定版。
- 保留 B 站剪貼簿連結的原生確認與跳轉、分享延伸功能。首頁已移除手動貼上按鈕。
- 減少 iOS 轉場和裝飾動畫。回歸測試請檢查 VoiceOver 左右滑動、三指換頁、連續朗讀、退出樓中樓後的焦點，以及從微信複製連結後的跳轉。

## 2026-12-14　2.2.1（6141）上一個穩定版

當時以 [2.2.1+6141 的原始碼](https://github.com/Wentsy/Accessibilibili/commit/f3b8a9b52b22c7c446984989822d6c14303ed0c0) 為準。[iOS 編譯紀錄](https://github.com/Wentsy/Accessibilibili/actions/runs/49126307583)可供核對。此版選擇性移植 PiliPlus 2.2.1 的修復，保留原有的無障礙介面。

- 6141 實機播放回報：騰訊雲可正常播放。Akamai 海外及阿里雲海外在本次測試網路下無法使用，原因未確認。此結果僅適用於該次測試環境。
- 選用 Akamai 時保留伺服器提供的完整簽名網址，缺少對應網址時沿用原始主線。網址選擇測試通過不代表該線路一定可連線。
- 本版沿用前幾版在 iPhone 12 上驗證過的 VoiceOver 改善。回歸時請檢查單指左右滑接續翻頁、觸摸邊緣不誤翻、精簡評論連續朗讀、長按選單，以及退出樓中樓後回到原評論。6141 本次回報以播放線路為主。

## 2026-11-29 三指切換標籤、列表翻頁與邊界載入（歷史基準）

希希已回報 iPhone 實測通過，指定 `6c2ab4c40fd926cb62d797b6c4ba022d405f417c` 作為當時的穩定程式碼基準。實測 IPA 的完整編譯版號未提供，以提交識別本版。

- 三指左右滑切換焦點所在層級的相鄰標籤，包含影片簡介／評論、首頁與其他標籤頁，以及首頁／動態／我的底部導航。成功切換時播放 iOS 原生翻頁音效，並朗讀選中的標籤名稱及位置，例如「已选定 评论，第 2 个标签，共 2 个」。
- 三指上下滑普通翻頁只播放 iOS 原生翻頁音效。實測曾加入方向及百分比朗讀，最後確認會打斷正在讀取的項目，因此移除，後續同步上游時須保留此音效專用行為。
- 三指向下先往回翻，已在頂端再次向下才刷新。三指向上先往下一頁翻，已在底端再次向上才載入更多。短列表及空列表也應支援對應邊界操作。
- 明確刷新、載入更多、忙碌、失敗及沒有更多內容等狀態仍保有相應語音回饋。背景自動預載保持安靜，評論連續朗讀沿用既有專項基準。
- 「我的」各區塊原有刷新按鈕已移除，改由頁首刷新觸發個人資料及各區塊查詢。UP 主個人頁支援刷新，重新取得資料時依原標籤識別保留所選分頁。「收到的讚」的獨立分頁回呼也已補齊。
- 詳細手勢規格、實作位置與後續上游對照見[三指翻頁與刷新穩定基準](VOICEOVER_FEED_REFRESH.md)及[影片頁穩定基準](VIDEO_PAGE_BASELINE.md)。本輪驗證依使用者回報記錄，未另行逐頁複測。

## 2026-11-29 VoiceOver 三指下滑重新整理（上一階段基準）

希希已在 iPhone 實測通過 `102dab2e038d71b7b7431bcae9dfbfcffc1fbd96`（版本 2.1.7+6100）。三指下滑預設往回翻一頁，已在頂端才刷新；空白或不可捲動的短內容可直接刷新。影片簡介與已開啟的相關推薦一起重新載入，不再使用重試按鈕。採用共用列表或下拉重新整理元件的頁面已接入；不將未逐頁確認的自訂頁面列入本次驗證範圍。詳見[影片頁穩定基準](VIDEO_PAGE_BASELINE.md)。

## 2026-11-29 播放器頂端固定進度列與倍速按鈕朗讀修復穩定基準

希希已在 iPhone 實測通過。後續同步官方 PiliPlus 時，以 `f6ef6f89b4ebdc0a6790fe3a2437a3ae46f2603b`（版本 2.1.7+6097）為本輪程式碼基準。開啟 VoiceOver 時影片播放進度固定於播放器頂端獨立一列，單指上下滑快轉／倒轉 10 秒；修正展開播放控制列時倍速按鈕之 VoiceOver 朗讀（移除重複提示與未內插的程式碼字串）。功能提交、使用體驗與合併時需保留的程式位置見[影片頁穩定基準](VIDEO_PAGE_BASELINE.md)。

## 2026-11-29 影片頁「更多選項」本片播放倍速快捷入口與穩定基準

希希已在 iPhone 實測通過。後續同步官方 PiliPlus 時，以 `0d5e0121ff891f17585a9feabd9b2a205b18651c`（版本 2.1.7+6093）為本輪程式碼基準。功能提交、使用體驗與合併時需保留的程式位置見[影片頁穩定基準](VIDEO_PAGE_BASELINE.md)。

## 2026-11-28 播放器彈幕、影片簡介與相關推薦

希希已在 iPhone 實測通過。後續同步官方 PiliPlus 時，以 `9b3e7034ebcb54ff3754c317f646e216e654d9e7` 為本輪程式碼基準。功能提交、使用體驗與合併時需保留的程式位置見[影片頁穩定基準](VIDEO_PAGE_BASELINE.md)。

## 2026-11-07：國際版互動與私信 VoiceOver 穩定基準

- 希希已在 iPhone 實機確認本次整合修復沒有問題，指定提交 `76b25ccf146f9e4ca8f3be525541c49cddb05030` 作為新的穩定程式碼基準。
- 本次基準包含國際版 UP 關注狀態、課程收藏改用主帳號狀態、部分評論旁白讚／踩的評論類型與狀態更新修正，以及私信編輯器的表情名稱朗讀和送出後完整文字／表情朗讀；連結操作保留。
- 這些修復承接 `86cdff3c8404afc3388b5fbdd357346a3c622018` 與 `0902f67ad`；實機驗證 IPA 為 `Accessibilibili_ios_2.1.7+6085.ipa`，App 版本 `2.1.7+6085`。
- 後續同步上游或修改相關互動時，須保留上述帳號分流、收藏狀態、評論操作與私信 VoiceOver 行為。

## 2026-11-07：動態評論與圖文評論穩定基準

- 希希回報本次修復測試完成，沒有問題；功能提交 `7039c1e8e864891cfa29ac2577e498017c3a3f7b` 作為新的穩定程式碼基準。
- 國際版帳號的圖文評論，在已有圖片資料時移除多餘的升級提示，保留評論內容與圖片標示。
- 動態詳細頁的 VoiceOver 評論沿用影片評論的預載、穩定閱讀節點與焦點捲動機制，改善左右滑動接續下一頁。同步上游時請保留 [實作細節](dynamic-comment-reading-handoff.md)。
- 本次確認範圍為上述修復；App 編譯版本號未提供，使用 commit 識別，不推測版號。先前評論連續朗讀與其他無障礙穩定基準繼續保留。

## 2026-11-05：先前穩定基準（評論連續朗讀）

- main 合併提交：`66af9a7f47ebe9357b3037aab261410d7d5d086e`（PR #5）。
- 使用者確認的功能提交：`bce82730dcfbe2d89b46f0d976af0a663e32be48`。
- 實機環境：iOS 18.7.8、iPhone VoiceOver。使用者確認目前已非常穩定，基本不會自行停止，指定作為後續開發與 PiliPlus 官方版同步的穩定基準。
- 驗證範圍是本輪評論連續朗讀改善；不表示所有歷史功能已在同一天重新完整驗證。偶發停止的確切原因仍未證實，不能直接判定全是網路問題。
- 基準以 commit 識別，不填寫推算的 App／CI build 號；實際編譯版本由 OC 處理。
- 先前各專項已確認的行為繼續保留；評論連續朗讀的現行實作以 [專項基準](comment-read-all-current-baseline.md) 為準，歷史實驗文件不得覆蓋這份現行規格。

## 先前穩定點（歷史紀錄）



- 使用者目前版本：**2.1.7+6047**（2026-11-03 希希 iPhone 實機測試目前正常）。
- 已驗證 App 程式碼基準：`9a1b241b8e2ec2d619801e6e139dc0974d51b72e`（Passport／私信整合與自動憑證刷新最新基準；CI 產出的實測 IPA 版本為 6047）。
- 本輪基準包含：Passport 登入來源保存、帳號來源感知的 gRPC／REST identity、私信頭像／整列開啟對話、重複簽名修正、登入裝置識別修正、推薦頁 identity 修正，以及 Passport OAuth 憑證自動刷新。
- 測試界線：目前已由希希安裝並確認主要功能暫時正常；自動刷新、私信長時間穩定性與完整 VoiceOver 回歸仍需後續實機持續觀察，不能把單次測試當成所有服務永久保證。
- 上一個穩定點：**2.1.6+6024**（`4ac3e757c`，同日驗證）；再上一個是 **2.1.3+5737**（`3767e1c670cf40dd7d04c1885c42fe7dbb2551bd`，2026-10-04 驗證）。IPA 都保留在 `F:\應用\Apps For iOS`，可隨時退回。
- 5722 以 5715 固定線路緩衝版（`efdab3d8`）為底，疊加本批開播與直播優化：
  - `7b314a1a`（5718）：一般影片開播時「確認網路類型」與「取得影片網址」並行進行，減少前後等待。
  - `eadd554e`（5719）：直播同時只允許一個重連；恢復、暫停或換台時取消舊重試；緩衝耗盡後約補 2 秒續播、起播不強制等滿。
  - `f7f6fc6`（5720）：直播貼圖移除焦點移動時的額外捲動＋固定識別；彈幕輸入框改用 iOS 原生編輯器（表情可朗讀名稱）；外層評論頂端三指下滑重新整理。
  - `44cb99d`（5721）：影片與動態外層評論統一支援頂端三指下滑重新整理、底端三指上滑載入更多，並朗讀進行中／完成／失敗／「沒有更多評論」狀態；樓中樓與表情不動，連續朗讀的自動載入保持安靜。
  - `ffa4a37`（5722）：直播彈幕列表直接支援三指手勢——滑到頂端後三指下滑重新整理並留在頂端；滑到底端後三指上滑更新到最新彈幕。
- 固定線路原則不變：不啟用自動選線、背景測速或頻繁換線；後續緩衝與開播優化都以維持希希選定的播放線路為前提。

## 開發與驗證流程

使用者已明確持續授權直接提交及合併至 `main`，不必逐次詢問；除非有獨立測試需求，不另外建立 PR。開發環境無法執行的編譯與實機測試，由 Hermes 編譯 IPA、使用者在 iPhone 上驗證。只有使用者回報測試通過後，才更新已驗證穩定基準；程式碼提交本身不代表已實測。

## 本輪實機確認通過

### 2026-10-04：簡介時間軸入口移除

- 實機驗證版本：**2.1.3+5737**（IPA：`Accessibilibili_ios_2.1.3+5737.ipa`）。
- 簡介的時間軸入口已全部移除：可見「時間軸」按鈕、VoiceOver 長按動作、文字選取長按選單中的「時間軸」項目；長按選單乾淨。
- 簡介文字中的有效時間戳仍可直接點擊跳轉，或走連結轉輪；移除的只有各長按／按鈕入口。
- 外層評論、樓中樓、展開簡介與收合簡介的轉輪行為不變，均以本輪實機測試結果為準。
- 本項修改 commit：`3767e1c670cf40dd7d04c1885c42fe7dbb2551bd`。

### 2026-10-01：時間軸轉輪取代舊長按時間軸選單

- 實機驗證版本：**2.1.3+5731**（IPA：`Accessibilibili_ios_2.1.3+5731.ipa`）。
- VoiceOver 的「連結」轉輪已可穩定提供影片評論／簡介中的一般連結與影片時間戳。
- 原本評論長按選單中的「時間軸」入口已移除，避免與現在穩定的轉輪功能重複。
- 評論文字中的有效時間戳仍保留直接點擊跳轉功能；移除的只有長按選單入口。
- 外層評論、樓中樓、展開簡介與收合簡介的轉輪行為均以本輪實機測試結果為準。
- 本項修改 commit：`ca03a68e75c8c270826ad8026bbdb36a1e5a7358`。

### 2026-10-01：影片評論／簡介連結與時間軸轉輪穩定

使用者回報目前版本已完成 iPhone VoiceOver 實機驗證，以下情境均正常：

- 影片外層評論中的一般連結與影片時間戳可透過 VoiceOver「連結」轉輪找到並啟用。
- 影片簡介在展開與收合兩種狀態都可使用同一套連結／時間軸轉輪。
- 評論樓中樓中的連結與影片時間戳也能穩定進入連結轉輪，不再因巢狀 BottomSheet／語意重建而遺失。
- 連續以 VoiceOver 左右滑動瀏覽不同影片時，外層評論與展開簡介的轉輪項目仍可穩定保留，不再偶發消失。
- 連結與時間戳共用 iOS 原生「連結」轉輪；一般左右滑動仍維持原本的評論／簡介閱讀順序，不把每個連結拆成普通焦點。
- 此次穩定化改用全域、由目前 VoiceOver 焦點驅動的 iOS 原生 Link Rotor，避免依賴個別 Flutter 語意節點的轉輪註冊生命週期。

本輪實機驗證完成後，將 2.1.3+5731 與當時的 main 的 cf2f6a2065c26f8bda4d5baf0644b0fc3ddeb786 視為影片連結／時間軸轉輪的穩定實作基準；若後續重構評論、樓中樓、影片簡介或 iOS VoiceOver 原生橋接，必須保留上述行為。



### 2026-09-13：UP 個人頁回翻穩定

使用者回報 UP 個人頁投稿列表目前沒有問題，確認先向右滑讀過多筆內容後，再以單指左滑往回讀，不再偶發：

- 亂跳到不相干的位置。
- 回翻時突然掉到最早期曾出現的語意邊界。
- 左右滑都撞牆、焦點無法再移動。

本輪根因是 UP 個人頁使用巢狀捲動：投稿列表位於 `ExtendedNestedScrollView` 內，影片卡片取得 VoiceOver 焦點時若使用 `Scrollable.ensureVisible`，Flutter 可能同時調整內層投稿列表與外層個人頁 viewport。左滑回翻靠近頂端時，外層 header 與內層列表一起移動會讓 VoiceOver 的語意焦點交接失效。

目前基準改為：UP 投稿影片卡片只讓最近的內層 `ScrollPosition` 執行 `ensureVisible`，不再牽動外層個人頁；其他已驗證頁面仍保留既有共用焦點同步行為。

### 2026-09-13：保存到相簿狀態穩定

使用者回報影片保存目前正常。保存狀態必須以目前影片 `cid` 個別管理，不可再使用全域「已保存」狀態污染其他影片。

目前行為基準：

- 未保存的影片顯示「保存到相簿」。
- 保存成功後，**原本同一顆按鈕**改成「已保存到相簿」，不在下方額外增加第二個狀態按鈕。
- 切到另一支尚未保存的影片，仍顯示「保存到相簿」。
- 回到已保存影片，只要對應相簿資產仍存在，就顯示「已保存到相簿」。
- App 重新進入前景或重新進入影片頁時，會用 PhotoKit `localIdentifier` 檢查該資產是否仍存在；若使用者已從 iPhone 相簿刪除，狀態回復為「保存到相簿」。
- PhotoKit local identifier 只存於裝置本地快取，不可跟設定匯出到其他裝置。
- 為了確認資產是否仍存在，iOS Photos 權限使用 `.readWrite`；若讀取權限暫時被撤銷，不應把「無權讀取」誤判成「照片已刪除」。

### 2026-09-11：評論跨頁與手感穩定

使用者回報 `fc8a520` 實測通過，確認左右滑評論明顯比 5669 順暢；同時保留大量評論跨頁連續閱讀修復。

大量評論跨頁沒有再出現讀到一半卡住、必須先往左退再往右滑才能繼續的問題。

### 2026-09-10：控制中心與進度同步穩定

使用者回報控制中心／通知中心播放控制與播放頁進度同步修復通過；首頁推薦、動態、觀看紀錄的 VoiceOver 三指邊界刷新與載入更多也實機通過。

- 從影片播放頁直接拉下控制中心或通知中心，系統可接管雙指雙擊播放／暫停，控制中心播放／暫停控制可用。
- 播放頁進度列的 VoiceOver 時間與百分比隨影片進度同步，保留上下滑調整進度。

以上只表示本輪相關功能已重新實測；其他歷史已驗證項目沿用既有成功結果，不表示每次都重新完整執行所有舊測試。

## 不可退步的整體基準

以下行為都屬於「不可因同步上游或重構而退步」的基準：

- 影片開始播放時，**不能中途截斷 VoiceOver 正在朗讀的語音**；影片聲音與旁白可以同時存在。
- 背景播放開啟時，播放中的影片退到主畫面或鎖屏後仍可播放。
- 播放中退背景後，可在背景暫停並再次播放。
- **前景先暫停，再退到主畫面／鎖屏，也能用 VoiceOver Magic Tap（雙指雙擊）重新播放。**
- 省電版 paused-first 背景方案已實測：退背景後等待 **10 秒**與 **1 分鐘**仍可繼續播放。
- 回到 App 後 VoiceOver 可以正常朗讀，沒有因背景播放修正造成旁白被切斷。
- 動態投票選項可由 VoiceOver 正確辨識、朗讀選取狀態並操作。
- 投票建立頁的「顯示投票比例」與「匿名投票」可朗讀勾選狀態，且不再被 VoiceOver 誤報為「已變暗」。
- 影片收藏面板中，每個收藏夾只形成一個 VoiceOver 操作節點；名稱、內容數量、公開／私密資訊與勾選狀態會合併朗讀，雙擊整列即可切換。
- 影片投幣面板中，硬幣餘額可正常朗讀；「同時點讚」會朗讀已勾選／未勾選。
- 原創影片可由 VoiceOver 直接找到「投1枚硬幣」與「投2枚硬幣」兩個按鈕；已實機確認雙擊「投2枚硬幣」可一次正常投出 2 枚。
- 轉載／非原創影片維持 Bilibili 原有限制，只提供最多 1 枚硬幣的投幣額度。
- 動態的 VoiceOver「造訪使用者」：普通已關注 UP 直接進會員頁；訂閱 UGC 合集的特殊動態也能進入真正 UP 主頁。
- 評論／回覆、連續閱讀、首頁分頁、底部導航、影視卡片與既有富文字無障礙規則仍應維持各專項基準文件中的實機成功行為。
- 影片頁的「顯示彈幕」會讀成「顯示彈幕，已開啟」或「顯示彈幕，已關閉」，不再讀出「變暗」或多餘的切換按鈕描述。
- 影片頁的「更多選項」只朗讀一次，雙擊可開啟包含快取等較少使用功能的選單。
- 影片頁「保存到相簿」必須維持本影片個別狀態，不得把上一支影片的「已保存」帶到另一支影片。
- 發表彈幕的預設顏色與 VIP 彩色彈幕可由 VoiceOver 朗讀名稱及選取狀態；自訂顏色可朗讀色碼並操作。
- 發表彈幕的清除輸入按鈕會朗讀「清除彈幕文字」，不再誤讀為「關閉按鈕」；發送按鈕維持可朗讀。
- 可重新整理及分批載入的列表支援 VoiceOver 三指邊界操作（包含首頁推薦、動態、觀看紀錄等）：**三指向下滑是往回翻頁／往列表頂端移動，到達頂端後再次向下滑會重新整理**；**三指向上滑是往下一頁，到達底端後再次向上滑會載入更多**。各列表方向一致，不得反轉。
- 一般三指上下翻頁只播放原生翻頁音效，避免方向或百分比提示中斷當前項目朗讀；三指左右切換標籤仍朗讀選取名稱及位置。
- 三指觸發重新整理或載入更多時，VoiceOver 會朗讀進行中、完成、失敗或「沒有更多內容」等狀態；一般自動預載不額外插入旁白。
- 動態頁單指滑動可跨過後續資料批次，不會在末端偶爾無法翻頁、跳回頂端或漏掉內容。
- UP 個人頁投稿列表向右讀與向左回翻都必須維持穩定；左滑不得牽動外層個人頁而造成焦點亂跳或左右撞牆。
- 含附圖的評論或樓中樓長按選單提供「分享評論圖片」；單張直接分享，多張可選擇圖片，分享內容只包含原始附圖。

## UP 個人頁投稿列表回翻基準

重點檔案：

```text
lib/common/a11y/a11y_focus_scroll.dart
lib/pages/member_video/view.dart
lib/pages/member_video/widgets/video_card_h_member_video.dart
lib/pages/member_video/controller.dart
lib/pages/member/view.dart
```

### 巢狀捲動規則

UP 投稿頁位於 `ExtendedNestedScrollView` 內。VoiceOver 聚焦影片卡片時：

- 一般共用頁面仍可使用既有 `a11yEnsureVisible` 行為。
- **UP 投稿影片必須使用 `nearestScrollableOnly: true`。**
- 此模式使用最近的 `scrollable.position.ensureVisible(...)`，只調整內層投稿列表。
- 不可改回會沿祖先一路捲動的 `Scrollable.ensureVisible(...)`，否則左滑回翻靠近頂端時可能重新牽動外層 header／個人頁 viewport。
- 右滑往後讀時，接近列表底部仍須保留既有預捲與提前載入能力。
- `KeyedSubtree` 的影片穩定 key、分頁時保留同一 list instance、追加資料時的焦點捲動抑制都不可任意移除。

### 回歸驗收

至少測：

- [ ] 從 UP 投稿頁連續右滑數頁後，再連續左滑返回。
- [ ] 多次跨分頁邊界左滑／右滑交替。
- [ ] 回翻接近頁面頂端時，焦點不跳到不相干的 header 或舊節點。
- [ ] 不出現左右滑都撞牆的死焦點。
- [ ] 右滑往後仍能持續載入，不因本修正而變成只能回翻不能前進。

## 影片頁控制與保存到相簿基準

重點檔案：

```text
lib/services/download/photo_export.dart
lib/pages/video/view.dart
ios/Runner/VideoPhotoExporter.swift
ios/Runner/Info.plist
```

### 播放頁控制

- 「顯示彈幕」是單一 VoiceOver 控制項，狀態使用「已開啟／已關閉」值；雙擊可切換。
- 有文字的「更多選項」不重複朗讀，雙擊可開啟選單；選單內保留快取、稍後再看、筆記、封面及其他原有功能。

### 保存到相簿

- 「保存到相簿」可由播放頁找到；保存目前影片分 P 後，實機已確認影片時長完整且有聲音。
- 保存成功後直接把同一顆按鈕改成「已保存到相簿」，不再額外顯示獨立 `PhotoExportStatus`。
- 保存狀態以影片 `cid` 分離，不可使用單一全域 completed 狀態。
- 原生成功建立 Photos asset 後，保存 `PHObjectPlaceholder.localIdentifier`。
- 重新進入頁面、切換影片或 App 回到前景時，依 local identifier 查詢資產是否仍存在。
- 使用者從相簿刪除該資產後，狀態必須回復為「保存到相簿」。
- local identifier 只存 `GStorage.localCache`，不得放入可匯出／匯入的設定資料。
- 沒有 Photos read 權限時保留 last-known 狀態，不把權限錯誤誤判成資產不存在。
- 舊版本已保存、但從未記錄 local identifier 的影片無法可靠反查；這類影片可能先顯示「保存到相簿」，重新用新版保存一次後才建立可追蹤紀錄。
- 保存流程的快取重用、音畫合成與下載完整性規格見 `docs/VIDEO_PHOTO_EXPORT.md`。

## 彈幕、動態與評論附圖分享基準

重點檔案：

```text
lib/pages/video/send_danmaku/view.dart
lib/pages/dynamics_tab/view.dart
lib/pages/video/reply/widgets/reply_item_grpc.dart
lib/utils/image_utils.dart
```

### 發表彈幕

- 每個色塊必須是單一、可操作的 VoiceOver 按鈕，朗讀顏色名稱及「已選取／未選取」。
- 自訂顏色入口朗讀「自訂彈幕顏色」；自訂色值會朗讀 6 位色碼；VIP 的透明色塊必須朗讀「彩色彈幕」。
- 清除鍵固定朗讀「清除彈幕文字」，不得沿用素材圖示的「關閉」語義；送出鍵仍朗讀「發送」。

### 動態翻頁

- 動態清單預先建立後續內容並在接近尾端時載入下一批，VoiceOver 單指滑動不可因 lazy layout 而停在最後一則。
- 新增資料、刪除動態或切換分類後，項目以動態 ID 保持節點身份，焦點與畫面不得跳回頂端。
- 清單與瀑布流都必須保留此行為。
- 三指向下滑回到頂端後再次向下滑可重新整理目前動態分類，三指向上滑到底後再次向上滑可載入下一批；方向不可與手勢相反。

### 原始評論附圖分享

- 只有 `content.pictures` 非空的評論／樓中樓長按選單顯示「分享評論圖片」。
- 單張直接開啟系統分享；多張先以「第 n 張圖片」選擇，取消不可分享任何檔案。
- 分享檔案必須是 `imgSrc` 的原始附圖，不能是含有評論文字、頭像或 QR code 的評論截圖。
- 既有「保存評論」保留；下載或使用者取消分享後，loading 遮罩必須關閉。

## iOS 影片音訊與背景播放基準

播放相關修改必須同時保住兩件事：

1. **VoiceOver 與影片音訊共存。** 前景播放不能搶走或掐斷 VoiceOver 語音。
2. **系統背景媒體控制可用。** 主畫面、鎖屏與 VoiceOver Magic Tap 必須能控制目前影片。

相關核心檔案包括：

```text
lib/services/audio_session.dart
lib/services/audio_handler.dart
lib/plugin/pl_player/controller.dart
packages/flutter_volume_controller/
packages/media_kit_libs_ios_video/ios/Classes/MediaKitLibsIosVideoPlugin.swift
ios/Runner/Info.plist
```

### 控制中心／通知中心與進度同步

- 不可只等 `didEnterBackground` 才交接：`UIScene.willDeactivateNotification` 與 Flutter inactive 都必須涵蓋，舊 iOS 使用 `willResignActiveNotification`。
- 回到 `didActivate`／`didBecomeActive`／resumed 才恢復前景 `mixWithOthers`，保留起播旁白共存與背景備援。
- 共用 `lib/common/widgets/progress_bar/audio_video_progress_bar.dart` 更新 progress、total、onSeek 與拖曳位置時，必須同步標記 semantics 更新；只有 `markNeedsPaint` 不會刷新 VoiceOver 快取。
- 不新增每秒主動朗讀或焦點跳轉。
- 完整修改與後續回歸清單見 `docs/IOS_OVERLAY_PLAYBACK_FIX.md`。

### paused-first 背景恢復的目前方案

真正需要保護的流程：

```text
前景播放 → 前景暫停 → 退背景／鎖屏 → Magic Tap 播放
```

目前已驗證方案：

- 只有「已暫停後交接至系統角色」的必要情況才啟動 native `AVAudioEngine + AVAudioPlayerNode`。
- 使用真實硬體 mixer format 建立零音量 PCM buffer。
- 只在系統角色交接轉場時播放約 **2 秒**，用來建立／維持 Now Playing 媒體所有權。
- 2 秒後完整停止 engine，不在整段背景暫停期間持續播放靜音音訊。
- 已實測 10 秒及 1 分鐘後仍可 Magic Tap 恢復。

後續更新若改動這段，至少要重新測：

- [ ] 前景播放 → 直接退背景 → 暫停 → 再播放。
- [ ] 前景播放 → 前景暫停 → 退主畫面 → 等 10 秒 → Magic Tap 播放。
- [ ] 前景播放 → 前景暫停 → 鎖屏 → 等 1 分鐘 → Magic Tap 播放。
- [ ] 背景播放期間鎖屏控制正常。
- [ ] 回到 App 後 VoiceOver 正常。
- [ ] 開始／恢復影片時不截斷 VoiceOver 正在說的句子。

完整背景音訊排查記錄另見：

```text
docs/IOS_BACKGROUND_AUDIO.md
docs/PLAYBACK_AUDIO_HANDOFF.md
docs/DANMAKU_DYNAMIC_IMAGE_A11Y.md
```

## 動態「造訪使用者」基準

重點檔案：

```text
lib/pages/dynamics/widgets/dynamic_panel.dart
```

### 普通已關注 UP

`AUTHOR_TYPE_NORMAL` 必須維持最簡單、最快的原路徑：

```text
module_author.mid → /member?mid=<UID>
```

不要為普通已關注 UP 加入額外 API 查詢或快取層。

### 訂閱 UGC 合集的特殊動態

Bilibili 的 `AUTHOR_TYPE_UGC_SEASON` 動態中，`module_author.mid` 可能是影片 aid，而不是 UP 主 UID，因此不能直接當會員 UID 使用。

目前穩定基準：

```text
UGC season aid
→ VideoHttp.videoIntro
→ response.owner.mid
→ /member?mid=<真正 UP 主 UID>
```

這條路徑已確認能正確進入發佈者頁面。

### 已撤回的合集快取實驗

以下歷史實驗不屬於目前穩定基準，日後不要自動重新套用：

```text
caf67d4dee23992bec1c5874b0267580c35c20ef  perf(a11y): cache subscribed UGC season owners
c05910dde5ae0900f65789b1247a4a41719adb95  perf(a11y): reuse UGC season owner cache
1dc1ab306a39b2b03b37e11fb110a55bf5563ae0  perf(a11y): prefer UGC season owner shortcut
```

## 動態投票穩定基準

`lib/pages/dynamics/widgets/vote.dart` 的每個投票選項、圖片投票與百分比選項都必須是單一可操作的 VoiceOver 節點。

朗讀內容應包含：

- 選項文字。
- 已選取／未選取狀態。
- 顯示比例時的百分比。
- 適當的「雙擊選擇／取消選擇」操作提示。

不能把圖片、勾選圖示、比例進度條、百分比 badge 與文字拆成一串重複焦點。

投票建立頁的「顯示投票比例」與「匿名投票」也必須各自是可切換且會朗讀狀態的控制項；外層 semantics 必須維持啟用狀態，不能再讓 VoiceOver 額外朗讀「已變暗」。

同步上游時，保留外層 `Semantics`、`enabled: true`、`selected/checked`、共用 `onTap` 與內層 `ExcludeSemantics` 的組合。

## 影片收藏面板穩定基準

重點檔案：

```text
lib/pages/fav_panel/view.dart
```

每個收藏夾的整列與右側 Checkbox **不能拆成兩個 VoiceOver 按鈕／焦點**。

目前基準做法：

- 外層 `Semantics` 把整個收藏夾合併成單一節點。
- `label` 朗讀收藏夾名稱。
- `value` 朗讀內容數量與公開／私密資訊。
- `checked` 提供已勾選／未勾選狀態。
- `onTap` 與視覺上的整列點擊共用同一切換邏輯。
- 內層 `ListTile`、圖示與 Checkbox 使用 `ExcludeSemantics`，避免重複焦點。

後續同步上游若收藏面板 UI 改版，仍要維持「一個收藏夾 = 一個 VoiceOver 操作節點」。

## 影片投幣面板穩定基準

重點檔案：

```text
lib/pages/video/pay_coins/view.dart
```

目前基準必須維持：

- 原創且尚有完整投幣額度的影片，VoiceOver 可直接左右滑找到兩個獨立按鈕：「投1枚硬幣」與「投2枚硬幣」。
- 雙擊「投1枚硬幣」直接投出 1 枚；雙擊「投2枚硬幣」直接投出 2 枚，不需要先操作視覺 PageView 或再找第二個確認按鈕。
- **「投2枚硬幣」已由 iPhone VoiceOver 實機驗證，可一次正常送出 2 枚硬幣。**
- 若影片已經投過 1 枚，剩餘額度只能再投 1 枚；2 枚選項不可誤導成仍可投 2 枚。
- 轉載／非原創影片依 Bilibili 原有限制最多只能投 1 枚。
- 餘額不足的投幣項目必須正確呈現停用狀態與提示。
- 硬幣餘額／已投硬幣資訊有獨立且清楚的 semantics。
- 「同時點讚」是單一 checkbox semantics，會朗讀已勾選／未勾選且可雙擊切換。
- 關閉投幣面板的圖片也必須有明確的「關閉投幣」按鈕語義。
- 視覺使用者原本的 PageView、左右箭頭、橫向選 1／2 枚、投幣動畫與拖曳行為仍要保留；這些視覺控制不應額外形成重複的 VoiceOver 焦點。

## 首頁與底部導航基準

### 底部導航

`lib/pages/main/view.dart` 不要重新加入只有朗讀「導覽列」但沒有實際作用的外層焦點。VoiceOver 觸摸瀏覽底部時，應直接遇到真正可操作的首頁、動態、我的等分頁按鈕。

### 首頁頂部分頁

`lib/pages/home/view.dart` 在 VoiceOver／accessible navigation 模式下：

- 每個頂部分頁是獨立可操作的 semantics 節點。
- 能朗讀分頁名稱與 selected 狀態。
- `Semantics.onTap` 必須直接依該分頁 index 切換。
- VoiceOver 模式使用直接 index／`IndexedStack` 行為，不把 `TabBarView` 的非同步 page warp 當作切頁核心。
- 非無障礙模式仍可維持 Pili Plus 原本的滑動分頁體驗。

若修改首頁分頁，至少壓測推薦 ↔ 直播、番劇 ↔ 影視，以及直播 ↔ 影視等跨多頁切換，不能出現雙擊無反應或落到相鄰頁。

## 影視卡片基準

`lib/pages/pgc_index/widgets/pgc_card_v_pgc_index.dart` 的 VoiceOver 資訊順序應維持：

```text
片名 → 集數／狀態 → 追劇數 → 出品／獨家等角標 → 按鈕
```

整張作品卡以主要單一可操作節點呈現，雙擊開啟作品與既有長按行為不可被語義整理破壞。

## 既有無障礙專項規格

本文件是「目前整體穩定點」的最高層指標；下列專項文件中的既有規則仍然有效：

```text
docs/ACCESSIBILITY_MAINTENANCE.md
docs/VOICEOVER_SEMANTICS_BASELINE.md
docs/IOS_RICH_TEXT_VOICEOVER_BASELINE.md
docs/LIVE_ACCESSIBILITY_BASELINE.md
docs/VOICEOVER_CONTINUOUS_READING.md
docs/COMMENT_PAGINATION_RECOVERY.md
docs/COMMENT_SWIPE_PERFORMANCE.md
docs/COMPOSER_DOCK.md
docs/COMPOSER_TOUCH_PRIORITY.md
docs/VIDEO_BUFFERING.md
docs/IOS_BACKGROUND_AUDIO.md
docs/PLAYBACK_AUDIO_HANDOFF.md
docs/VIDEO_PHOTO_EXPORT.md
```

尤其不要因更新 Pili Plus 上游而退回：

- iOS 富文字圖片／表情在 VoiceOver 的正確朗讀與逐字瀏覽。
- 評論／樓中樓、發表評論與發表回覆控制項的可達性。
- 三指翻頁、VoiceOver 焦點與 viewport 同步。
- VoiceOver 連續閱讀。
- 播放緩衝優化。
- 首頁與動態等頁面的既有語義整理。
- UP 個人頁投稿列表的左右滑焦點穩定。
- 影片保存狀態按影片分離及刪除後重新可保存。

## 本輪重要 commits

以下重要修正都包含在目前已驗證 App 基準 `18e4c35` 的 ancestry 中：

```text
f2ae922820e20ef8864afba60e451a4fa7c78505  fix(ios): preserve VoiceOver speech during playback
334d747e088f6b43712f46b9ac6d68750397cb2b  fix(a11y): expose poll selection state
cc667db9c824dc422bb3a34b47f1999e5d5b7a26  fix(a11y): trim redundant poll labels
6097c507ffcfda8ab4bac8b2c8cf2d19cc5224cd  fix(ios): preserve playback session during volume observation
a30dbbe67c37553e89c3d9e05eda97640df1819a  fix(ios): promote background playback for Magic Tap
3bc7523d5579a65719d5900c4edee6945e2db16d  Fix VoiceOver visit user for subscribed UGC seasons
1379558fc289fd14163a9710cb4e41c7370fc316  fix(ios): keep paused media resumable in background
b7392297bd52aecd3f7ce80382a15ddee9312208  fix(ios): use hardware audio format for pause bridge
0cd4b40f7982e4ccc2f87841e9c16a56bb2b52f2  fix(ios): prime paused background media without continuous silent audio
7a6fa83e1d3639057adf65339a269cfb1f56324f  fix(a11y): keep vote toggles enabled for VoiceOver
26c746bcbe0ee229bb81fd05d5e8c96ac502d3f5  fix(a11y): merge favorite folder controls
a31ac99b488eaf6bf4e76c5d17f02e9a09ff68d1  fix(a11y): expose coin controls to VoiceOver
3fc0d658b5f247c8dd919089cfa4efdea4a70e5d  fix(a11y): expose direct one and two coin actions
84d046b346921a01afb26b01455a324483010eb0  fix(a11y): recover continuous comment paging across all reply views
fc8a520ce92833c19b43741c387a9cb45e5889ec  fix(a11y): restore smooth comment swipe behavior
74bead3e9e1753571a6800268e329d9dd6fe1aa4  fix: replace photo export status with per-video button state
c9a2cc24b8059bfa01dd7fe56685c2c6fefa9281  fix(ios): track exported Photos assets by local identifier
1303a484ff34ed2e05cff3d71d4f42bc6c5b5346  fix: keep Photos asset identifiers device-local
c7e3d5721a524613314f16f2b1469ad3d96db1ea  chore(ios): explain Photos read access for export state
44db81f704acf4b08cbaacc633ab37146239e298  fix(a11y): constrain focus visibility to nearest scrollable
18e4c35bbe7176029e95bbb784244ce5bc801691  fix(a11y): keep member video focus inside inner scroll
```


## 影片卡片分享穩定基準（2026-09-14 實機驗證）

重點檔案：

```text
lib/common/widgets/video_share_dialog.dart
lib/common/widgets/video_card/video_card_v.dart
lib/common/widgets/video_card/video_card_h.dart
```

- 首頁及其他影片列表的影片卡片，VoiceOver 上滑操作中的「分享」可正常開啟影片分享介面。
- 分享介面使用與影片播放頁相同的分享選單，包含「複製連結」、「其它app打开」及手機上的「分享視頻」等選項。
- 雙擊「分享視頻」後可正常進入 iOS 系統分享介面，不會停在「正在開啟分享」或顯示「分享介面開啟失敗」。
- 影片卡缺少 bvid 時可由 aid 換算影片識別碼；無法取得影片資訊時才提示失敗。
- 分享視窗的關閉、複製連結及後續分享操作都使用目前視窗的 Navigator，不會因 VoiceOver 自訂動作造成路由失效。
- 已實機驗證：2026-09-14，首頁影片卡上下滑選單分享成功。

本次修正 commits：

```text
c62b027d101dbad274cb96f734b8d7e988d86016  fix(a11y): use player dialog presentation for video card sharing
263827f257f69da7ebf606ca9044bbeb1b625105  fix: use app Material UI library for video share dialog
```

## 同步 Pili Plus 上游時的最低驗收

每次更新官方版本後，在把新版視為 Accessibilibili 新基準前，至少用 iPhone VoiceOver 確認：

- [ ] 首頁／動態／我的等主要頁面左右滑與觸摸瀏覽正常。
- [ ] 首頁頂部分頁切換穩定。
- [ ] 三指左右切換影片簡介／評論、首頁子標籤及底部導航時，有原生音效及已選定標籤名稱、位置提示。
- [ ] 普通三指上下翻頁有原生音效，正在朗讀的項目不被方向或百分比公告打斷。
- [ ] 可刷新／分批載入的頁面於頂端再次下滑刷新、底端再次上滑載入更多，具備狀態回饋；空列表亦可刷新。
- [ ] 「我的」頁首三指下滑刷新及 UP 主頁刷新正常，原本選定的 UP 主分頁仍可辨識。
- [ ] 評論與回覆可找到、可操作。
- [ ] 大量評論跨頁連續閱讀沒有卡死、異常跳焦點或需要先退一步才能繼續。
- [ ] 評論單指左右滑手感沒有明顯變卡。
- [ ] UP 個人頁投稿列表右滑可持續前進，左滑跨頁回翻不亂跳、不撞牆。
- [ ] 動態投票可朗讀狀態並投票。
- [ ] 投票建立頁「顯示投票比例」與「匿名投票」會朗讀勾選狀態，且不會朗讀「已變暗」。
- [ ] 普通動態「造訪使用者」直接進正確 UP 主頁。
- [ ] UGC 合集動態「造訪使用者」能進真正 UP 主頁。
- [ ] 影片收藏面板每個收藏夾只停一次焦點，能朗讀勾選狀態並雙擊切換。
- [ ] 投幣面板能朗讀硬幣餘額與「同時點讚」狀態。
- [ ] 原創且可投 2 枚的影片能直接找到「投1枚硬幣」與「投2枚硬幣」兩個 VoiceOver 按鈕。
- [ ] 雙擊「投2枚硬幣」可一次正常投出 2 枚。
- [ ] 轉載／非原創影片不會錯誤提供超過 1 枚的可用投幣額度。
- [ ] 播放影片不切斷 VoiceOver。
- [ ] 播放中退背景仍可播放／暫停／恢復。
- [ ] 前景暫停後退背景，Magic Tap 仍可恢復。
- [ ] 回前景後 VoiceOver 正常。
- [ ] 播放頁直接拉下控制中心／通知中心，雙指雙擊可播放／暫停，控制中心按鈕可用。
- [ ] 播放頁進度列時間及百分比持續同步，上下滑仍可調整進度。
- [ ] 首頁及其他影片卡片上滑「分享」可開啟同一分享介面，並能進入 iOS 系統分享。
- [ ] 保存影片後同一按鈕變成「已保存到相簿」，切到其他未保存影片不會誤顯示已保存。
- [ ] 已保存影片若從 Photos 刪除，重新進前景／回到頁面後可恢復「保存到相簿」。

任何一項失敗，都應視為上游同步 regression，而不是直接覆蓋目前無障礙實作。


## 2026-09-23：2.1.3+5722 開播並行＋直播手勢版正式穩定

- 使用者實際測試版本：2.1.3+5722。
- 已驗證程式碼基準：`ffa4a3711a2a3ca4a09cf79fa3f064d94940092c`。
- 基底為 5715 固定線路緩衝版（`efdab3d8`），實際測試與穩定版號為 2.1.3+5722。
- 希希 2026-09-23 實機驗證通過；直播短暫網路波動不再連續重開、手動暫停不會被舊重試打斷，直播彈幕與外層評論的三指手勢可用。
- 普遍影片開播等待縮短（網路類型確認與影片網址取得並行）；固定線路、預讀、鎖屏保護與評論程式維持 5715 行為。
- 自動選線方案仍不納入穩定基準；本批所有優化都以維持使用者選定的線路為前提。

## 2026-09-22：2.1.3+5715 固定線路緩衝版正式穩定

- 使用者實際測試版本：2.1.3+5715。
- 已驗證程式碼基準：efdab3d88fd8f2811a40b36e2f770d92c47243ca。
- 基底為使用者選定的 2.1.3+5708（263827f257f69da7ebf606ca9044bbeb1b625105），實際測試與穩定版號為 2.1.3+5715。
- 使用者實測確認：網路穩定時，開播與進入樓中樓的載入速度較快；弱網時緩衝改善仍保留。
- 保留連續預讀與分塊銜接，盡量在前一段載入後立即準備下一段；不加入開播前測速或等待。
- 自動選線方案不納入穩定基準。實測顯示穩定網路下背景頻繁換線可能增加等待、反而影響順暢度；後續除非另有明確測試，不重新啟用。
- 評論區進入樓中樓的載入速度先以本版觀察，沒有另改評論程式。

本版本已由使用者確認可作為後續開發基準。

## 2026-10-23：2.1.6+6024 同步上游 PiliPlus 2.1.6.2 後正式穩定

- 使用者實際測試版本：**2.1.6+6024**（IPA：`Accessibilibili_ios_2.1.6+6024.ipa`）。
- 已驗證程式碼基準：`4ac3e757c`；上游同步 merge commit 為 `c00ba3108`（PiliPlus main 至 2026-10-22，`006c0fdd1`）。
- 本版是 2.1.3 之後第一次完整同步上游（277 commits），衝突 53 個全數解完，適配 commit `b68d9c8f6`。
- 希希 2026-10-23 實機驗證通過的項目：
  - 影片外層評論、樓中樓、展開簡介、收合簡介四情境的「連結」與「時間軸」轉輪全部正常。
  - 發表評論頁：「公式」（上游新增的 LaTeX 轉換）與「轉到動態」都會朗讀已選取／未選取，切換時有即時朗讀。
  - 發表評論／發表彈幕的 iOS 原生編輯器已接回，編輯區內的表情會朗讀名稱，不再只唸「附件」。
  - 底部導航列：VoiceOver 開啟時不隨捲動隱藏；從影片等子頁面返回主頁會重置狀態並重建，不會再被 VoiceOver 忽略。
  - 樓中樓（及其他底部面板）打開時底層語義會關閉，滑到最後一則不會穿牆跑到外層評論。
  - 直播聊天面板：每條彈幕合併成單一元素，唸「某某說：內容，幾點幾分發送」；彈幕內表情唸「名字 貼圖」；回覆／造訪／更多操作收在上滑動作。
  - 直播發彈幕的清除鍵朗讀「清除輸入內容」。
  - 觀看紀錄：每條紀錄合併成單一元素，功能選單收在上滑自訂動作，不再插在影片與影片之間。
- 本版仍沿用上游原版、尚未補回自家 a11y 的頁面（下次改動時優先補）：播放器控制列、動態頁留言區、發彈幕面板細節、歷史分頁細節、下載面板。
- 基準判定：後續修改以此版為底，不再以 2.1.3+5737 為開發底。

## 2026-10-23（第二輪）：2.1.6+6028 導航列與 @ 轉輪

- 使用者實際測試版本：**2.1.6+6028**（IPA：`Accessibilibili_ios_2.1.6+6028.ipa`）。
- 已驗證程式碼基準：`3773e43`。
- 實機驗證通過項目：
  - **底部導航列**：切換首頁／動態／我的時會重建導航列並重判 `useBottomNav`，加上 VoiceOver 開啟時不隨捲動隱藏、從子頁面返回時重置狀態。任一分頁都不會再讓底部三顆消失或被 VoiceOver 忽略；動態分頁也不會再卡住出不去。
  - **@ 使用者轉輪**：留言（外層評論與樓中樓）中被 @ 的使用者會出現在 VoiceOver「連結」轉輪，項目為「@某某 的主頁」，啟動後直接進入該使用者個人空間。
- 實作重點：
  - `lib/pages/main/view.dart`：`_navWorker`（`ever(selectedIndex)`）→ 重判 `useBottomNav` + 遞增 `_navEpoch`（`KeyedSubtree` 換 key 重建導航列）；`didPopNext` 同樣重置 `barOffset`／`showBottomBar` 並重建。
  - `lib/common/a11y/video_text_links.dart`：新增 `atNameToMid` 參數，把 `ReplyInfo.content.atNameToMid` 轉成 `A11yTextLink`（label「@名字 的主頁」，activate → `/member?mid=`）。
  - `lib/common/a11y/reply_semantics.dart`：呼叫端傳入 `replyItem.content.atNameToMid`。
- 注意：不要為了解決導航列可達性而改動 VoiceOver 朗讀順序（曾把導航列排到內容前面，希希否決，已 revert）。導航列應固定在最底部、靠重建與狀態重置恢復。
