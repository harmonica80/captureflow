mod annotation;
mod capture;
mod diagnostics;
#[cfg(target_os = "macos")]
mod macos;
#[cfg(not(target_os = "macos"))]
mod selector;
#[cfg(target_os = "macos")]
#[path = "selector_macos.rs"]
mod selector;
mod settings;
mod sticker;
mod sticker_store;
use tauri::{Emitter, Manager};
use tauri_plugin_global_shortcut::{GlobalShortcutExt, ShortcutState};

#[tauri::command]
fn capture_virtual_desktop(app: tauri::AppHandle) -> Result<capture::DesktopSnapshot, String> {
    capture::capture_virtual_desktop(&app)
}

#[tauri::command]
fn list_monitors() -> Result<Vec<capture::MonitorInfo>, String> {
    capture::list_monitors()
}

#[tauri::command]
async fn select_screen_area(
    app: tauri::AppHandle,
) -> Result<Option<selector::SelectionSnapshot>, String> {
    selector::select_area(app, None).await
}

#[tauri::command]
async fn repeat_last_selection(
    app: tauri::AppHandle,
) -> Result<selector::SelectionSnapshot, String> {
    tauri::async_runtime::spawn_blocking(move || selector::repeat_last_area(app))
        .await
        .map_err(|error| format!("重複擷取執行緒異常結束：{error}"))?
}

#[tauri::command]
async fn repeat_history_selection(
    app: tauri::AppHandle,
    selection: capture::RectInfo,
) -> Result<Option<selector::SelectionSnapshot>, String> {
    selector::select_area(app, Some(selection)).await
}

#[tauri::command]
async fn capture_monitor(
    app: tauri::AppHandle,
    device_name: String,
) -> Result<selector::SelectionSnapshot, String> {
    tauri::async_runtime::spawn_blocking(move || selector::capture_monitor(app, &device_name))
        .await
        .map_err(|error| format!("指定螢幕擷取執行緒異常結束：{error}"))?
}

#[tauri::command]
async fn open_sticker(
    app: tauri::AppHandle,
    image_path: String,
    x: i32,
    y: i32,
    document: Option<sticker::EditableDocument>,
    sticker_id: Option<u64>,
) -> Result<u64, String> {
    tauri::async_runtime::spawn_blocking(move || {
        if let Some(id) = sticker_id {
            sticker::update(&app, id, image_path, document.ok_or("缺少貼圖編輯資料。")?)?;
            Ok(id)
        } else {
            sticker::open(&app, image_path, x, y, document)
        }
    })
    .await
    .map_err(|error| format!("貼圖處理執行緒異常結束：{error}"))?
}

#[tauri::command]
async fn unpin_sticker(sticker_id: u64) -> Result<(), String> {
    tauri::async_runtime::spawn_blocking(move || sticker::unpin(sticker_id))
        .await
        .map_err(|error| format!("貼圖處理執行緒異常結束：{error}"))?
}

#[tauri::command]
fn export_selection(
    app: tauri::AppHandle,
    image_path: String,
    destination: String,
) -> Result<(), String> {
    use std::path::Path;

    let source =
        std::fs::canonicalize(&image_path).map_err(|error| format!("無法讀取擷圖來源：{error}"))?;
    let app_data = std::fs::canonicalize(
        app.path()
            .app_data_dir()
            .map_err(|error| error.to_string())?,
    )
    .map_err(|error| format!("無法讀取應用程式資料目錄：{error}"))?;
    if !source.starts_with(&app_data) {
        return Err("只能匯出 CaptureFlow 產生的擷圖。".into());
    }
    let format = match Path::new(&destination)
        .extension()
        .and_then(|extension| extension.to_str())
        .map(str::to_ascii_lowercase)
        .as_deref()
    {
        Some("png") => image::ImageFormat::Png,
        Some("jpg" | "jpeg") => image::ImageFormat::Jpeg,
        Some("webp") => image::ImageFormat::WebP,
        _ => return Err("請使用 .png、.jpg、.jpeg 或 .webp 副檔名。".into()),
    };
    image::open(source)
        .map_err(|error| format!("無法解碼擷圖：{error}"))?
        .save_with_format(destination, format)
        .map_err(|error| format!("無法儲存圖片：{error}"))
}

#[tauri::command]
async fn run_capability_diagnostics() -> Result<diagnostics::CapabilityReport, String> {
    tauri::async_runtime::spawn_blocking(diagnostics::run)
        .await
        .map_err(|error| error.to_string())?
}

#[tauri::command]
fn get_settings(app: tauri::AppHandle) -> Result<settings::SettingsView, String> {
    settings::view(&app)
}

#[tauri::command]
fn update_capture_shortcut(
    app: tauri::AppHandle,
    shortcut: String,
) -> Result<settings::SettingsView, String> {
    settings::update_shortcut(&app, shortcut)
}

#[tauri::command]
fn update_preferences(
    app: tauri::AppHandle,
    history_limit: u32,
    default_save_directory: String,
    launch_at_startup: bool,
    language: String,
) -> Result<settings::SettingsView, String> {
    let view = settings::update_preferences(
        &app,
        history_limit,
        default_save_directory,
        launch_at_startup,
        language,
    )?;
    annotation::prune_history(&app, history_limit as usize)?;
    Ok(view)
}

#[tauri::command]
fn clear_capture_history(app: tauri::AppHandle) -> Result<(), String> {
    annotation::clear_history(&app)
}

#[tauri::command]
fn delete_capture_history_entry(app: tauri::AppHandle, project_path: String) -> Result<(), String> {
    annotation::delete_history_entry(&app, &project_path)
}
#[tauri::command]
fn reveal_file(image_path: String) -> Result<(), String> {
    #[cfg(target_os = "macos")]
    std::process::Command::new("/usr/bin/open")
        .args(["-R", &image_path])
        .spawn()
        .map_err(|e| format!("無法開啟 Finder：{e}"))?;
    #[cfg(windows)]
    {
        std::process::Command::new("explorer.exe")
            .arg(format!("/select,{image_path}"))
            .spawn()
            .map_err(|error| format!("無法開啟檔案總管：{error}"))?;
    }
    Ok(())
}

#[tauri::command]
fn record_client_error(app: tauri::AppHandle, context: String, message: String) {
    settings::append_error(&app, &context, &message);
}

#[tauri::command]
fn save_annotation_project(
    app: tauri::AppHandle,
    image_path: String,
    canvas_width: u32,
    canvas_height: u32,
    objects: serde_json::Value,
    destination: Option<String>,
) -> Result<String, String> {
    annotation::save_project(
        &app,
        &image_path,
        canvas_width,
        canvas_height,
        objects,
        destination,
    )
}

#[tauri::command]
fn auto_save_annotation_project(
    app: tauri::AppHandle,
    image_path: String,
    canvas_width: u32,
    canvas_height: u32,
    objects: serde_json::Value,
    history_image_path: Option<String>,
    history_project_path: Option<String>,
) -> Result<String, String> {
    annotation::auto_save_project(
        &app,
        &image_path,
        canvas_width,
        canvas_height,
        objects,
        history_image_path.as_deref(),
        history_project_path.as_deref(),
    )
}

#[tauri::command]
fn list_capture_history(app: tauri::AppHandle) -> Result<Vec<annotation::HistoryEntry>, String> {
    annotation::list_history(&app)
}

#[tauri::command]
fn load_annotation_project_from(
    app: tauri::AppHandle,
    project_path: String,
) -> Result<annotation::AnnotationProject, String> {
    annotation::load_project_from(&app, &project_path)
}

#[tauri::command]
fn load_latest_annotation_project(
    app: tauri::AppHandle,
    image_path: String,
) -> Result<annotation::AnnotationProject, String> {
    annotation::load_latest_project(&app, &image_path)
}

#[tauri::command]
fn save_edited_image(
    app: tauri::AppHandle,
    image_path: String,
    width: u32,
    height: u32,
    rgba: Vec<u8>,
) -> Result<(), String> {
    annotation::save_edited_image(&app, &image_path, width, height, rgba)
}

#[tauri::command]
fn save_composited_image(
    app: tauri::AppHandle,
    width: u32,
    height: u32,
    rgba: Vec<u8>,
) -> Result<String, String> {
    annotation::save_composited_image(&app, width, height, rgba)
}

fn focus_main_window(app: &tauri::AppHandle) {
    if let Some(window) = app.get_webview_window("main") {
        let _ = window.unminimize();
        let _ = window.show();
        let _ = window.set_focus();
    }
}

fn launch_selection(app: tauri::AppHandle) {
    tauri::async_runtime::spawn(async move {
        match selector::select_area(app.clone(), None).await {
            Ok(Some(selection)) => {
                focus_main_window(&app);
                let _ = app.emit("captureflow://selection-complete", selection);
            }
            Ok(None) => {}
            Err(error) => {
                settings::append_error(&app, "selection.global_shortcut", &error);
                focus_main_window(&app);
                let _ = app.emit("captureflow://selection-error", error);
            }
        }
    });
}

#[cfg_attr(mobile, tauri::mobile_entry_point)]
pub fn run() {
    tauri::Builder::default()
        .manage(settings::SettingsState::default())
        .plugin(tauri_plugin_single_instance::init(|app, _args, _cwd| {
            focus_main_window(app);
        }))
        .plugin(tauri_plugin_opener::init())
        .plugin(tauri_plugin_clipboard_manager::init())
        .plugin(tauri_plugin_dialog::init())
        .plugin(
            tauri_plugin_global_shortcut::Builder::new()
                .with_handler(|app, _shortcut, event| {
                    if event.state() == ShortcutState::Pressed {
                        launch_selection(app.clone());
                    }
                })
                .build(),
        )
        .setup(|app| {
            sticker::restore(app.handle());
            settings::initialize(app.handle())?;
            let shortcut = settings::view(app.handle())?.capture_shortcut;
            let tray = tauri::tray::TrayIconBuilder::new()
                .tooltip(format!("CaptureFlow · {shortcut} 開始擷圖"))
                .icon(
                    app.default_window_icon()
                        .ok_or("missing application icon")?
                        .clone(),
                )
                .on_tray_icon_event(|tray, event| {
                    if let tauri::tray::TrayIconEvent::Click {
                        button: tauri::tray::MouseButton::Left,
                        button_state: tauri::tray::MouseButtonState::Up,
                        ..
                    } = event
                    {
                        focus_main_window(tray.app_handle());
                    }
                });
            #[cfg(target_os = "macos")]
            let tray = {
                use tauri::menu::{Menu, MenuItem};
                let show =
                    MenuItem::with_id(app, "mac-show", "開啟 CaptureFlow", true, None::<&str>)?;
                let capture =
                    MenuItem::with_id(app, "mac-capture", "開始擷圖", true, None::<&str>)?;
                let quit =
                    MenuItem::with_id(app, "mac-quit", "結束 CaptureFlow", true, None::<&str>)?;
                let menu = Menu::with_items(app, &[&show, &capture, &quit])?;
                tray.menu(&menu)
                    .on_menu_event(|app, event| match event.id.as_ref() {
                        "mac-show" => focus_main_window(app),
                        "mac-capture" => launch_selection(app.clone()),
                        "mac-quit" => {
                            focus_main_window(app);
                            if let Some(window) = app.get_webview_window("main") {
                                let _ = window.close();
                            }
                        }
                        _ => {}
                    })
            };
            tray.build(app)?;
            Ok(())
        })
        .invoke_handler(tauri::generate_handler![
            capture_virtual_desktop,
            list_monitors,
            select_screen_area,
            repeat_last_selection,
            repeat_history_selection,
            capture_monitor,
            open_sticker,
            unpin_sticker,
            export_selection,
            run_capability_diagnostics,
            get_settings,
            update_capture_shortcut,
            update_preferences,
            clear_capture_history,
            delete_capture_history_entry,
            reveal_file,
            record_client_error,
            save_annotation_project,
            auto_save_annotation_project,
            list_capture_history,
            load_latest_annotation_project,
            load_annotation_project_from,
            save_edited_image,
            save_composited_image
        ])
        .build(tauri::generate_context!())
        .expect("error while building tauri application")
        .run(|_app, _event| {
            #[cfg(target_os = "macos")]
            match _event {
                tauri::RunEvent::Exit => macos::shutdown(),
                tauri::RunEvent::ExitRequested { api, .. } => {
                    if let Some(window) = _app.get_webview_window("main") {
                        api.prevent_exit();
                        focus_main_window(_app);
                        let _ = window.close();
                    }
                }
                tauri::RunEvent::WindowEvent {
                    label,
                    event: tauri::WindowEvent::Destroyed,
                    ..
                } if label == "main" => _app.exit(0),
                tauri::RunEvent::Reopen { .. } => focus_main_window(_app),
                _ => {}
            }
        });
}
