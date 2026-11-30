# CaptureFlow 0.5.23

- 截取畫面與主編輯器的新圓形及圓角矩形編號預設使用白色字。兩種編號都可手動換色或選擇依底色自動使用黑字或白字。
- 新增編號的白字會作為明確的文字色存入 JSON。既有編號依專案內的顏色設定顯示。

## 驗證

- 前端建置、15 項 Edge 瀏覽器測試、Rust 格式檢查與差異檢查通過。新增測試涵蓋兩種編號的預設色塊、畫布字色和 JSON 儲存資料。
- 指定的標註白字 #FFFFFF 對預設紅底 #FF3B30 約為 3.55:1。截取工具列標示文字色的黑色 A 圖示對白色色塊為 21:1。
- 以 Windows 免安裝 EXE 實測。截取畫面的圓形與圓角矩形編號，預設色塊、數字皆為白色。主編輯器保留兩個截取標註的白字，另新建兩種編號也顯示白字。四個物件儲存至 JSON 後皆為 #FFFFFF。測試後以 SHA-256 確認 262 份原有應用程式資料均已還原。

## 正式版下載

- [Windows 免安裝正式版 EXE](https://github.com/harmonica80/captureflow/releases/download/v0.5.23/CaptureFlow-portable.exe) · [GitHub 正式發佈頁](https://github.com/harmonica80/captureflow/releases/tag/v0.5.23)
- 已實際下載公開版並比對 SHA-256，與通過 Windows 實測的 EXE 一致。下載無須登入。

## 測試版建置紀錄

- [Windows 免安裝測試版 ZIP](https://github.com/harmonica80/captureflow/actions/runs/46453452116/artifacts/15396441521) · [GitHub Actions 建置紀錄](https://github.com/harmonica80/captureflow/actions/runs/46453452116)
- GitHub 下載需要登入，成品保存至 2027 年 2 月 28 日 23:42（臺灣時間）。
- ZIP 內為 `CaptureFlow-portable.exe`，版本 0.5.23，來源提交 `e9e979f`，大小 6,771,712 bytes。
- EXE 的 SHA-256 為 `4A03351F1DF2D262ED6836A5D3AB945B482918A926602A910ACFE6C0675EAB7B`，已與 Actions 紀錄核對。
