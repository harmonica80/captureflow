use super::{sticker_store, EditRequest, StickerImage, StickerRecord};
use serde_json::{json, Value};
use std::{
    collections::HashMap,
    io::{BufRead, BufReader, Write},
    path::PathBuf,
    process::{ChildStdin, Stdio},
    sync::{Arc, Mutex, OnceLock},
};
use tauri::{Emitter, Manager};

type Input = Arc<Mutex<ChildStdin>>;
static SESSIONS: OnceLock<Mutex<HashMap<u64, Input>>> = OnceLock::new();
fn sessions() -> &'static Mutex<HashMap<u64, Input>> {
    SESSIONS.get_or_init(|| Mutex::new(HashMap::new()))
}
fn send(id: u64, value: &Value) -> Result<(), String> {
    let input = sessions()
        .lock()
        .map_err(|_| "貼圖狀態鎖定失敗")?
        .get(&id)
        .cloned()
        .ok_or("這張貼圖已關閉，請重新建立。")?;
    let mut input = input.lock().map_err(|_| "貼圖輸入鎖定失敗")?;
    writeln!(input, "{value}")
        .and_then(|_| input.flush())
        .map_err(|e| e.to_string())
}
pub fn start(
    app: tauri::AppHandle,
    record: StickerRecord,
    path: PathBuf,
    _image: StickerImage,
) -> Result<(), String> {
    let mut child = crate::macos::command("sticker")?
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .stderr(Stdio::inherit())
        .spawn()
        .map_err(|e| format!("無法啟動 Mac 貼圖：{e}"))?;
    let mut input = child.stdin.take().ok_or("Mac 貼圖輸入遺失")?;
    writeln!(input, "{}", json!({"record":record})).map_err(|e| e.to_string())?;
    input.flush().map_err(|e| e.to_string())?;
    let output = child.stdout.take().ok_or("Mac 貼圖輸出遺失")?;
    let id = record.id;
    let (ready_tx, ready_rx) = std::sync::mpsc::sync_channel(1);
    sessions()
        .lock()
        .map_err(|_| "貼圖狀態鎖定失敗")?
        .insert(id, Arc::new(Mutex::new(input)));
    std::thread::Builder::new()
        .name(format!("captureflow-mac-sticker-{id}"))
        .spawn(move || {
            for line in BufReader::new(output).lines().map_while(Result::ok) {
                let Ok(value) = serde_json::from_str::<Value>(&line) else {
                    continue;
                };
                if value["event"].as_str() == Some("ready") {
                    let _ = ready_tx.try_send(Ok(()));
                }
                if value["event"].as_str() == Some("error") {
                    let _ = ready_tx.try_send(Err(value["message"]
                        .as_str()
                        .unwrap_or("無法開啟 Mac 貼圖。")
                        .to_string()));
                }
                match value["event"].as_str() {
                    Some("state") | Some("ready") => {
                        if let Ok(state) =
                            serde_json::from_value::<StickerRecord>(value["record"].clone())
                        {
                            sticker_store::upsert(&path, &state);
                        }
                    }
                    Some("edit") => {
                        if let Ok(state) =
                            serde_json::from_value::<StickerRecord>(value["record"].clone())
                        {
                            if let Some(project_path) = state.project_path {
                                let scale = crate::macos::call("monitors", &json!({}))
                                    .ok()
                                    .and_then(|v| v["scale"].as_f64())
                                    .unwrap_or(1.0);
                                let _ = app.emit(
                                    "captureflow://edit-sticker",
                                    EditRequest {
                                        id,
                                        project_path,
                                        x: (state.x as f64 * scale).round() as i32,
                                        y: (state.y as f64 * scale).round() as i32,
                                    },
                                );
                                if let Some(main) = app.get_webview_window("main") {
                                    let _ = main.unminimize();
                                    let _ = main.show();
                                    let _ = main.set_focus();
                                }
                            }
                        }
                    }
                    Some("close") => sticker_store::remove(&path, id),
                    Some("error") => crate::settings::append_error(
                        &app,
                        "mac.sticker",
                        value["message"].as_str().unwrap_or("Mac 貼圖錯誤"),
                    ),
                    _ => {}
                }
            }
            let _ = ready_tx.try_send(Err("Mac 貼圖元件在開啟前已結束。".to_string()));
            let _ = child.wait();
            if let Ok(mut map) = sessions().lock() {
                map.remove(&id);
            }
        })
        .map_err(|e| e.to_string())?;
    match ready_rx.recv_timeout(std::time::Duration::from_secs(8)) {
        Ok(result) => result,
        Err(_) => {
            let _ = send(id, &json!({"action":"shutdown"}));
            Err("Mac 貼圖視窗未能在時限內開啟，請查看應用程式日誌。".into())
        }
    }
}
pub fn run(app: tauri::AppHandle, record: StickerRecord, path: PathBuf, image: StickerImage) {
    let handle = app.clone();
    if let Err(error) = start(app, record, path, image) {
        crate::settings::append_error(&handle, "mac.sticker.restore", &error);
    }
}
pub fn unpin(id: u64) -> Result<(), String> {
    send(id, &json!({"action":"unpin"}))
}
pub fn replace(
    id: u64,
    path: String,
    project_path: Option<String>,
    _image: StickerImage,
) -> Result<(), String> {
    send(
        id,
        &json!({"action":"replace","imagePath":path,"projectPath":project_path}),
    )
}
pub fn shutdown() {
    let ids = sessions()
        .lock()
        .map(|map| map.keys().copied().collect::<Vec<_>>())
        .unwrap_or_default();
    for id in ids {
        let _ = send(id, &json!({"action":"shutdown"}));
    }
}
