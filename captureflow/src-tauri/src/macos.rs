use crate::capture::{MonitorInfo, RectInfo};
use serde::Deserialize;
use serde_json::{json, Value};
use std::{
    io::Write,
    path::PathBuf,
    process::{Command, Stdio},
    sync::atomic::{AtomicU64, Ordering},
};

static NEXT: AtomicU64 = AtomicU64::new(0);

pub fn temporary(extension: &str) -> PathBuf {
    std::env::temp_dir().join(format!(
        "captureflow-{}-{}.{}",
        std::process::id(),
        format!(
            "{}-{}",
            std::time::SystemTime::now()
                .duration_since(std::time::UNIX_EPOCH)
                .unwrap_or_default()
                .as_nanos(),
            NEXT.fetch_add(1, Ordering::Relaxed)
        ),
        extension
    ))
}

pub fn command(mode: &str) -> Result<Command, String> {
    let executable = std::env::current_exe().map_err(|e| e.to_string())?;
    let directory = executable.parent().ok_or("無法取得 Mac 應用程式目錄")?;
    let bundled = directory.join("captureflow-native");
    let helper = if bundled.is_file() {
        bundled
    } else {
        let target = if cfg!(target_arch = "aarch64") {
            "aarch64"
        } else {
            "x86_64"
        };
        PathBuf::from(env!("CARGO_MANIFEST_DIR"))
            .join("binaries")
            .join(format!("captureflow-native-{target}-apple-darwin"))
    };
    if !helper.is_file() {
        return Err("Mac 原生元件遺失，請重新解壓縮完整 CaptureFlow.app。".into());
    }
    let mut cmd = Command::new(helper);
    cmd.arg(mode);
    Ok(cmd)
}

pub fn call(mode: &str, request: &Value) -> Result<Value, String> {
    let mut child = command(mode)?
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .stderr(Stdio::piped())
        .spawn()
        .map_err(|e| format!("無法啟動 Mac 元件：{e}"))?;
    let input = serde_json::to_vec(request).map_err(|e| e.to_string())?;
    if let Some(mut stdin) = child.stdin.take() {
        stdin
            .write_all(&input)
            .and_then(|_| stdin.write_all(b"\n"))
            .map_err(|e| e.to_string())?;
    }
    let output = child.wait_with_output().map_err(|e| e.to_string())?;
    let response: Value = serde_json::from_slice(&output.stdout).map_err(|e| {
        format!(
            "Mac 元件回應錯誤：{e} {}",
            String::from_utf8_lossy(&output.stderr)
        )
    })?;
    if !output.status.success() || response.get("error").is_some() {
        return Err(response["error"]
            .as_str()
            .unwrap_or("Mac 原生操作失敗")
            .to_string());
    }
    Ok(response)
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct MacFrame {
    pub image_path: PathBuf,
    pub virtual_desktop: RectInfo,
    pub monitors: Vec<MonitorInfo>,
    pub scale: f64,
}

pub fn snapshot() -> Result<MacFrame, String> {
    let path = temporary("png");
    let response = call("snapshot", &json!({"imagePath": path}));
    match response.and_then(|v| serde_json::from_value(v).map_err(|e| e.to_string())) {
        Ok(frame) => Ok(frame),
        Err(error) => {
            let _ = std::fs::remove_file(path);
            Err(error)
        }
    }
}

pub fn sticker_points(
    mut record: crate::sticker_store::StickerRecord,
) -> Result<crate::sticker_store::StickerRecord, String> {
    let info = call("monitors", &json!({}))?;
    let scale = info["scale"].as_f64().unwrap_or(1.0).max(1.0);
    record.x = (record.x as f64 / scale).round() as i32;
    record.y = (record.y as f64 / scale).round() as i32;
    record.width = (record.width as f64 / scale).round().max(80.0) as i32;
    record.height = (record.height as f64 / scale).round().max(60.0) as i32;
    Ok(record)
}

pub fn shutdown() {
    super::sticker::shutdown_macos();
}
