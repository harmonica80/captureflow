# CaptureFlow 0.5.24-mac.1 測試版
支援目標：macOS 12 或更新版本；Apple Silicon 與 Intel 分開建置。
獨立識別碼 tw.harmonica80.captureflow.mactest，避免與正式版設定混用。

## 安裝及測試
1. 解壓縮 ZIP，將 CaptureFlow.app 拖到「應用程式」。
2. 本版僅 ad-hoc 簽署，沒有 Apple 公證。若 macOS 阻擋，依「系統設定 → 隱私權與安全性」的提示允許開啟。
3. 按開始擷圖，拖曳框選，Esc 取消。首次使用依系統提示允許螢幕錄製，必要時完全退出並重開。
4. 測試擷取到編輯器、文字／箭頭／馬賽克、PNG/JPEG/WebP 儲存、複製、歷程與重新啟動後開啟專案。
5. 預設快捷鍵 Option+Shift+A；請另外測試 Retina 與外接螢幕。

## 範圍
使用 macOS 系統框選，尚無 Windows 原生框選工具列、放大鏡及長截圖。
桌面貼圖、指定螢幕、完整虛擬桌面、重複上次／歷史範圍、登入自啟動與 Windows OCR 診斷尚未移植。
系統框選不回傳全域座標，因此歷程不提供範圍重擷取；圖片編輯以實際像素尺寸處理。
本機是 Windows；Mac 啟動、權限、快捷鍵、剪貼簿與 Retina 行為尚待實機驗證。
此版供測試，不取代 Windows 正式版。

## 對比檢查
新增 Mac 提示使用不透明背景 #14261e、文字 #ffffff，對比超過 15:1。
提示為靜態文字，沒有 hover、active、disabled 或 selected 狀態。
其餘介面沿用現有樣式；WKWebView／Retina 實際顯示仍待實機檢查。