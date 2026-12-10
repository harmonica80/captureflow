use crate::capture::{MonitorInfo, RectInfo};
use serde::{Deserialize, Serialize};
use serde_json::{json, Value};
use std::{
    fs,
    path::PathBuf,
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
    pub objects: Vec<Value>,
    pub sticker_id: Option<u64>,
}
#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct NativeSelection {
    selection: RectInfo,
    #[serde(default)]
    corner_radius: i32,
    #[serde(default)]
    objects: Vec<Value>,
    #[serde(default)]
    pin: bool,
    image_path: String,
    preview_path: String,
}
struct Guard;
impl Guard {
    fn acquire() -> Result<Self, String> {
        if CAPTURING.swap(true, Ordering::SeqCst) {
            Err("擷取進行中，請先完成或按 Esc 取消。".into())
        } else {
            Ok(Self)
        }
    }
}
impl Drop for Guard {
    fn drop(&mut self) {
        CAPTURING.store(false, Ordering::SeqCst);
    }
}

struct HiddenMain {
    window: Option<tauri::WebviewWindow>,
    restore: bool,
}
impl HiddenMain {
    fn new(app: &AppHandle) -> Result<Self, String> {
        let window = app.get_webview_window("main");
        let restore = window
            .as_ref()
            .is_some_and(|w| w.is_visible().unwrap_or(false) && !w.is_minimized().unwrap_or(false));
        if restore {
            if let Some(w) = &window {
                w.hide().map_err(|e| e.to_string())?;
            }
        }
        std::thread::sleep(std::time::Duration::from_millis(200));
        Ok(Self { window, restore })
    }
}
impl Drop for HiddenMain {
    fn drop(&mut self) {
        if self.restore {
            if let Some(w) = &self.window {
                let _ = w.show();
                let _ = w.set_focus();
            }
        }
    }
}

pub async fn select_area(
    app: AppHandle,
    initial_selection: Option<RectInfo>,
) -> Result<Option<SelectionSnapshot>, String> {
    tauri::async_runtime::spawn_blocking(move || {
        let _guard = Guard::acquire()?;
        let _hidden = HiddenMain::new(&app)?;
        let frame = crate::macos::snapshot()?;
        let result = (|| {
            if let Some(rect) = initial_selection {
                validate_rect(rect, frame.virtual_desktop)?;
            }
            let directory = output_directory(&app)?;
            let stamp = timestamp()?;
            let image = directory.join(format!("selection-{stamp}.png"));
            let preview = directory.join(format!("preview-{stamp}.png"));
            let preferences = crate::settings::view(&app)?;
            let english = preferences.language == "en";
            let value = crate::macos::call(
                "select",
                &json!({
                    "imagePath": frame.image_path, "virtualDesktop": frame.virtual_desktop,
                    "monitors": frame.monitors, "scale": frame.scale,
                    "initialSelection": initial_selection, "english": english,
                    "outputPath": image, "previewPath": preview, "defaultSaveDirectory": preferences.default_save_directory,
                    "preferencesPath": directory.parent().unwrap().join("mac-selector.json")
                }),
            );
            let value = match value {
                Ok(v) => v,
                Err(e) => {
                    let _ = fs::remove_file(&image);
                    let _ = fs::remove_file(&preview);
                    return Err(e);
                }
            };
            if value["cancelled"].as_bool() == Some(true) {
                let _ = fs::remove_file(&image);
                let _ = fs::remove_file(&preview);
                return Ok(None);
            }
            let selection: NativeSelection =
                serde_json::from_value(value).map_err(|e| e.to_string())?;
            // Only accept images produced at the paths we provided to the native process.
            if PathBuf::from(&selection.image_path) != image
                || PathBuf::from(&selection.preview_path) != preview
            {
                return Err("Mac 選取結果路徑不一致。".into());
            }
            validate_rect(selection.selection, frame.virtual_desktop)?;
            let mut snapshot = finish(
                &app,
                &image,
                selection.selection,
                selection.corner_radius,
                selection.objects,
                &frame.monitors,
                frame.virtual_desktop,
            )?;
            if selection.pin {
                snapshot.sticker_id = Some(crate::sticker::open(
                    &app,
                    selection.preview_path,
                    snapshot.selection.x,
                    snapshot.selection.y,
                    Some(crate::sticker::EditableDocument {
                        source_image: snapshot.image_path.clone(),
                        canvas_width: snapshot.width as u32,
                        canvas_height: snapshot.height as u32,
                        objects: Value::Array(snapshot.objects.clone()),
                    }),
                )?);
            } else {
                let _ = fs::remove_file(&preview);
            }
            Ok(Some(snapshot))
        })();
        let _ = fs::remove_file(frame.image_path);
        result
    })
    .await
    .map_err(|e| format!("Mac 擷取執行緒異常：{e}"))?
}

fn timestamp() -> Result<u128, String> {
    Ok(SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map_err(|e| e.to_string())?
        .as_nanos())
}
fn output_directory(app: &AppHandle) -> Result<PathBuf, String> {
    let dir = app
        .path()
        .app_data_dir()
        .map_err(|e| e.to_string())?
        .join("poc-b");
    fs::create_dir_all(&dir).map_err(|e| e.to_string())?;
    Ok(dir)
}
fn validate_rect(rect: RectInfo, desktop: RectInfo) -> Result<(), String> {
    let x = i64::from(rect.x) - i64::from(desktop.x);
    let y = i64::from(rect.y) - i64::from(desktop.y);
    if rect.width < 2
        || rect.height < 2
        || x < 0
        || y < 0
        || x + i64::from(rect.width) > i64::from(desktop.width)
        || y + i64::from(rect.height) > i64::from(desktop.height)
    {
        return Err("擷取範圍已超出目前螢幕，請重新框選。".into());
    }
    Ok(())
}
fn finish(
    app: &AppHandle,
    image: &std::path::Path,
    selection: RectInfo,
    radius: i32,
    objects: Vec<Value>,
    monitors: &[MonitorInfo],
    desktop: RectInfo,
) -> Result<SelectionSnapshot, String> {
    let (width, height) = image::image_dimensions(image).map_err(|e| e.to_string())?;
    let metadata = image.with_extension("json");
    let info = json!({"schemaVersion":2,"platform":"macos","coordinateSpace":"uniformDesktopPixels",
        "capturedAtUnixMs":timestamp()?/1_000_000,"virtualDesktop":desktop,
        "selection":selection,"monitors":monitors,"cornerRadius":radius});
    fs::write(
        &metadata,
        serde_json::to_vec_pretty(&info).map_err(|e| e.to_string())?,
    )
    .map_err(|e| e.to_string())?;
    let directory = image.parent().ok_or("擷取目錄遺失")?;
    fs::write(directory.parent().unwrap().join("last-selection.json"),
        serde_json::to_vec(&json!({"selection":selection,"cornerRadius":radius,"desktop":desktop,"monitors":monitors})).map_err(|e| e.to_string())?).map_err(|e| e.to_string())?;
    // Save layout per capture so historical coordinates cannot silently select
    // different content after monitor reconnect, relocation or scale changes.
    Ok(SelectionSnapshot {
        image_path: image.to_string_lossy().into_owned(),
        metadata_path: metadata.to_string_lossy().into_owned(),
        selection,
        width: width as i32,
        height: height as i32,
        corner_radius: radius,
        objects,
        sticker_id: None,
    })
}
fn recapture(
    app: AppHandle,
    area: Option<RectInfo>,
    monitor: Option<&str>,
    radius: i32,
) -> Result<SelectionSnapshot, String> {
    let _guard = Guard::acquire()?;
    let _hidden = HiddenMain::new(&app)?;
    let frame = crate::macos::snapshot()?;
    let result = (|| {
        let rect = if monitor == Some("virtual-desktop") {
            frame.virtual_desktop
        } else if let Some(device) = monitor {
            frame
                .monitors
                .iter()
                .find(|m| m.device_name == device)
                .ok_or("找不到指定螢幕，請重新選擇。")?
                .bounds
        } else {
            area.ok_or("缺少擷取範圍。")?
        };
        validate_rect(rect, frame.virtual_desktop)?;
        let image = image::open(&frame.image_path)
            .map_err(|e| e.to_string())?
            .into_rgba8();
        let mut image = image::imageops::crop_imm(
            &image,
            (rect.x - frame.virtual_desktop.x) as u32,
            (rect.y - frame.virtual_desktop.y) as u32,
            rect.width as u32,
            rect.height as u32,
        )
        .to_image();
        let output = output_directory(&app)?.join(format!("selection-{}.png", timestamp()?));
        rounded_alpha(&mut image, radius);
        image.save(&output).map_err(|e| e.to_string())?;
        finish(
            &app,
            &output,
            rect,
            radius,
            Vec::new(),
            &frame.monitors,
            frame.virtual_desktop,
        )
    })();
    let _ = fs::remove_file(frame.image_path);
    result
}
pub fn repeat_last_area(app: AppHandle) -> Result<SelectionSnapshot, String> {
    let path = app
        .path()
        .app_data_dir()
        .map_err(|e| e.to_string())?
        .join("last-selection.json");
    let value: Value =
        serde_json::from_slice(&fs::read(path).map_err(|_| "尚無上次擷取範圍，請先框選。")?)
            .map_err(|e| e.to_string())?;
    let rect = serde_json::from_value(value["selection"].clone()).map_err(|e| e.to_string())?;
    let previous: Vec<MonitorInfo> = serde_json::from_value(value["monitors"].clone())
        .map_err(|_| "舊擷取缺少顯示器配置，請重新框選。")?;
    let current = crate::capture::list_monitors()?;
    if layout_signature(&previous) != layout_signature(&current) {
        return Err("顯示器位置或縮放已變更，請重新框選以免擷取錯誤位置。".into());
    }
    let radius = value["cornerRadius"]
        .as_i64()
        .unwrap_or(0)
        .clamp(0, i32::MAX as i64) as i32;
    recapture(app, Some(rect), None, radius)
}
pub fn capture_monitor(app: AppHandle, device_name: &str) -> Result<SelectionSnapshot, String> {
    recapture(app, None, Some(device_name), 0)
}
fn layout_signature(monitors: &[MonitorInfo]) -> Vec<String> {
    let mut signature: Vec<_> = monitors
        .iter()
        .map(|m| {
            format!(
                "{}:{}:{}:{}:{}:{}",
                m.device_name,
                m.bounds.x,
                m.bounds.y,
                m.bounds.width,
                m.bounds.height,
                m.scale_factor
            )
        })
        .collect();
    signature.sort();
    signature
}
fn rounded_alpha(image: &mut image::RgbaImage, radius: i32) {
    let (width, height) = image.dimensions();
    let radius = radius.max(0).min(width.min(height) as i32 / 2) as u32;
    for y in 0..radius {
        for x in 0..radius {
            let dx = radius as f64 - x as f64 - 0.5;
            let dy = radius as f64 - y as f64 - 0.5;
            let alpha = (radius as f64 + 0.5 - dx.hypot(dy)).clamp(0.0, 1.0);
            for (px, py) in [
                (x, y),
                (width - 1 - x, y),
                (x, height - 1 - y),
                (width - 1 - x, height - 1 - y),
            ] {
                let pixel = image.get_pixel_mut(px, py);
                pixel.0[3] = (pixel.0[3] as f64 * alpha).round() as u8;
            }
        }
    }
}
#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn rounded_recapture_preserves_center_and_cuts_corners() {
        let mut image = image::RgbaImage::from_pixel(40, 30, image::Rgba([200, 100, 50, 255]));
        rounded_alpha(&mut image, 12);
        assert_eq!(image.get_pixel(0, 0).0[3], 0);
        assert_eq!(image.get_pixel(20, 15).0[3], 255);
        assert_eq!(image.get_pixel(0, 0).0[3], image.get_pixel(39, 29).0[3]);
    }
    #[test]
    fn validates_negative_origin_and_overflow() {
        let desktop = RectInfo {
            x: -2000,
            y: -1000,
            width: 6000,
            height: 3000,
        };
        assert!(validate_rect(
            RectInfo {
                x: -1900,
                y: -900,
                width: 300,
                height: 200
            },
            desktop
        )
        .is_ok());
        assert!(validate_rect(
            RectInfo {
                x: i32::MAX,
                y: 0,
                width: i32::MAX,
                height: 20
            },
            desktop
        )
        .is_err());
        assert!(validate_rect(
            RectInfo {
                x: -2001,
                y: 0,
                width: 10,
                height: 10
            },
            desktop
        )
        .is_err());
    }
}
