# CaptureFlow

CaptureFlow 是一套螢幕擷圖與物件式標註工具，提供 Windows 免安裝版與 Mac 版，兩個平台的介面與功能一致。目標是讓每一次擷圖都能繼續編輯，而不是輸出後就失去原始標註資料。

## 主要特色

- 支援多螢幕、混合 DPI、框選範圍及整個螢幕擷取。
- 支援長擷圖：框選可捲動內容後，在工具列啟用長擷圖，直接在綠框內捲動頁面即可；往上捲回再往下也能正確接續。畫面不閃爍，程式會在背景比對重疊區域、持續拼接並顯示右側預覽。
- 矩形、圓形、線條、畫筆、曲線箭頭、文字、圓形與圓角矩形編號及馬賽克標註。矩形、圓形、線條與箭頭支援實線、虛線、點線及點劃線。
- 圖章工具（編輯器）：7 色數字圖章，數字可像編號一樣調整；另有游標圖章與 36 個常用圖示圖章。
- 局部放大鏡（編輯器與框選工具列都能使用）：拖曳框選要放大的地方，旁邊會自動出現放大圖，像圖說一樣指向原位置。提供 5 種樣式（圓形＋連接線、圓形＋箭頭、原地放大、圓角方框＋連接線、圓形對話框），倍率 1.5×／2×／3×／4×，可開關倍率標籤與陰影。拖曳放大圖可移動位置，拖小圓點可移動放大範圍或調整大小；被馬賽克蓋住的內容放大後仍是馬賽克。
- 框選螢幕後可直接標註、擷取或釘選，也可從歷史擷圖叫回原有範圍並先行調整。
- 標註物件可以重新選取、移動、調整粗細、顏色與大小。
- JSON 專案會內嵌原始擷圖，移至其他電腦後仍可重新編輯。
- 自動保存最近的擷圖與可編輯專案，保留數量可在偏好設定調整。
- 支援複製圖片、另存圖片及建立置頂貼圖。
- 可自訂全域擷圖快捷鍵、預設圖片儲存資料夾及開機自動執行。
- 介面語言可選繁體中文或英文，預設為繁體中文。
- 關閉主視窗時可選擇最小化至系統匣或結束應用程式。
- 提供淺色與深色主題，預設使用淺色介面。
- 啟動時以非阻塞方式檢查 GitHub 是否有新版本。

## 基本使用方式

1. Windows：執行 `CaptureFlow-portable.exe`，不需要安裝。Mac：解壓縮 zip，把 CaptureFlow.app 移到「應用程式」後開啟。
2. 按下「框選螢幕範圍」，或使用預設快捷鍵 `Alt+Shift+A`。
3. 在框選工具列直接標註，或確認擷取後再到主編輯器標註。可選取物件修改設定。
4. 使用右下角縮放控制調整圖片顯示比例。
5. 使用工具列輸出圖片、複製至剪貼簿、建立置頂貼圖或儲存 JSON 專案。
6. 從左側「歷史擷圖記錄」或「開啟 JSON 專案」繼續過去的編輯工作。

錄製 CaptureFlow 操作示範時，請在外部工具選擇「顯示器」或「整個螢幕」作為來源，讓獨立的框選視窗和工具列一併入鏡。

## 下載

- [Windows 免安裝版](https://github.com/harmonica80/captureflow/releases/latest/download/CaptureFlow-portable.exe)
- Mac 版（macOS 12 以上）：[Apple Silicon（M 系列晶片）](https://github.com/harmonica80/captureflow/releases/download/v0.5.24/CaptureFlow-0.5.24-macOS-AppleSilicon.zip) · [Intel](https://github.com/harmonica80/captureflow/releases/download/v0.5.24/CaptureFlow-0.5.24-macOS-Intel.zip)
- [版本更新紀錄](https://github.com/harmonica80/captureflow/releases/latest)

Windows 可能會對未簽章的免安裝程式顯示 SmartScreen 提醒。Mac 版未經 Apple 公證，第一次開啟若被阻擋，請在 Finder 按右鍵選「打開」，或到「系統設定 → 隱私權與安全性」允許；擷圖需要「螢幕錄製」權限。請確認下載來源及發布頁提供的 SHA-256 後再執行。

## 開發與授權

- 開發者：[述文老師](https://harmonica80.blogspot.com/)
- 專案首頁：[harmonica80/captureflow](https://github.com/harmonica80/captureflow)
- Windows 與 Mac 的 release 編譯由 GitHub Actions 執行，本機不需要安裝 Visual Studio Build Tools 或 Xcode。

目前仍在持續開發階段，歡迎透過 GitHub Issues 回報操作問題與建議。
