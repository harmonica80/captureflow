use crate::capture::RectInfo;
use serde::Serialize;
use std::{
    fs,
    sync::atomic::{AtomicBool, Ordering},
    time::{SystemTime, UNIX_EPOCH},
};
use tauri::{AppHandle, Manager};
static CAPTURING: AtomicBool = AtomicBool::new(false);
#[derive(Clone, Debug, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct SelectionSnapshot {
    pub image_path: String,
    pub metadata_path: String,
    pub selection: RectInfo,
    pub width: i32,
    pub height: i32,
    pub corner_radius: i32,
    pub objects: Vec<serde_json::Value>,
    pub sticker_id: Option<u64>,
}
pub async fn select_area(
    app: AppHandle,
    initial_selection: Option<RectInfo>,
) -> Result<Option<SelectionSnapshot>, String> {
    if initial_selection.is_some() {
        return Err("Mac 測試版尚未支援歷史範圍重擷取，請重新框選。".into());
    }
    tauri::async_runtime::spawn_blocking(move || capture_interactive(app))
        .await
        .map_err(|e| format!("Mac 擷取執行緒異常：{e}"))?
}
fn capture_interactive(app: AppHandle) -> Result<Option<SelectionSnapshot>, String> {
    if CAPTURING.swap(true, Ordering::SeqCst) {
        return Err("擷取進行中，請先完成或按 Esc 取消。".into());
    }
    struct Guard;
    impl Drop for Guard {
        fn drop(&mut self) {
            CAPTURING.store(false, Ordering::SeqCst);
        }
    }
    let _guard = Guard;
    let directory = app
        .path()
        .app_data_dir()
        .map_err(|e| e.to_string())?
        .join("poc-b");
    fs::create_dir_all(&directory).map_err(|e| e.to_string())?;
    let timestamp = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map_err(|e| e.to_string())?
        .as_nanos();
    let image_path = directory.join(format!("selection-{timestamp}.png"));
    let metadata_path = image_path.with_extension("json");
    let window = app.get_webview_window("main");
    let visible = window
        .as_ref()
        .and_then(|w| w.is_visible().ok())
        .unwrap_or(false);
    if visible {
        if let Some(w) = &window {
            w.hide().map_err(|e| e.to_string())?;
        }
    }
    std::thread::sleep(std::time::Duration::from_millis(250));
    let result = std::process::Command::new("/usr/sbin/screencapture")
        .args(["-i", "-s", "-x", "-t", "png"])
        .arg(&image_path)
        .output();
    if visible {
        if let Some(w) = &window {
            let _ = w.show();
            let _ = w.set_focus();
        }
    }
    let output = result.map_err(|e| format!("無法啟動 macOS 系統擷取：{e}"))?;
    if !image_path.exists() {
        let detail = String::from_utf8_lossy(&output.stderr);
        if !detail.trim().is_empty() {
            return Err(format!(
                "未能擷取畫面，請檢查系統設定中的螢幕錄製權限，並重新啟動程式。{detail}"
            ));
        }
        return Ok(None);
    }
    if !output.status.success() {
        let _ = fs::remove_file(&image_path);
        return Err("macOS 系統擷取失敗，請檢查螢幕錄製權限。".into());
    }
    let (width, height) = image::image_dimensions(&image_path).map_err(|e| e.to_string())?;
    // Global coordinates are unavailable; omit selection in metadata to prevent incorrect recapture.
    fs::write(
        &metadata_path,
        serde_json::to_vec_pretty(&serde_json::json!({
            "schemaVersion": 1, "platform": "macos", "width": width,
            "height": height, "globalSelectionAvailable": false
        }))
        .map_err(|e| e.to_string())?,
    )
    .map_err(|e| e.to_string())?;
    Ok(Some(SelectionSnapshot {
        image_path: image_path.to_string_lossy().into_owned(),
        metadata_path: metadata_path.to_string_lossy().into_owned(),
        selection: RectInfo {
            x: 0,
            y: 0,
            width: width as i32,
            height: height as i32,
        },
        width: width as i32,
        height: height as i32,
        corner_radius: 0,
        objects: Vec::new(),
        sticker_id: None,
    }))
}
pub fn repeat_last_area(_app: AppHandle) -> Result<SelectionSnapshot, String> {
    Err("Mac 測試版尚未支援重複上次範圍，請重新框選。".into())
}
pub fn capture_monitor(_app: AppHandle, _device_name: &str) -> Result<SelectionSnapshot, String> {
    Err("Mac 測試版請使用系統框選；指定螢幕擷取尚未移植。".into())
}
