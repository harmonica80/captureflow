import "./App.css";
import { isNewerVersion, hasMacApplication } from "./versionUpdates";
import AnnotationEditor, { type AnnotationObject, type EditableStickerDocument, type EditorHandle } from "./AnnotationEditor";
import { getVersion } from "@tauri-apps/api/app";
import { invoke } from "@tauri-apps/api/core";
import { listen } from "@tauri-apps/api/event";
import { Image } from "@tauri-apps/api/image";
import { join } from "@tauri-apps/api/path";
import { writeImage } from "@tauri-apps/plugin-clipboard-manager";
import { ask, open, save } from "@tauri-apps/plugin-dialog";
import { getCurrentWindow } from "@tauri-apps/api/window";
import { useEffect, useRef, useState } from "react";

type RectInfo = { x: number; y: number; width: number; height: number };
type StickerEditRequest = { id: number; projectPath: string; x: number; y: number };
type MonitorInfo = {
  deviceName: string;
  bounds: RectInfo;
  scaleFactor: number;
  isPrimary: boolean;
};
type SelectionSnapshot = {
  imagePath: string;
  metadataPath: string;
  selection: RectInfo;
  width: number;
  height: number;
  cornerRadius?: number;
  objects?: AnnotationObject[];
  stickerId?: number;
};
type SettingsView = {
  captureShortcut: string;
  defaultShortcut: string;
  logPath: string;
  historyLimit: number;
  defaultSaveDirectory: string;
  launchAtStartup: boolean;
  language: "zh-TW" | "en";
};
type Project = {
  sourceImage: string;
  canvasWidth: number;
  canvasHeight: number;
  objects: AnnotationObject[];
};
type HistoryEntry = {
  projectPath: string;
  imagePath: string;
  createdAtUnixMs: number;
  canvasWidth: number;
  canvasHeight: number;
  selection: RectInfo | null;
  thumbnailDataUrl?: string;
  rangeThumbnailDataUrl?: string;
};
type CaptureTarget = { kind: "area" } | { kind: "monitor"; deviceName: string } | { kind: "history"; selection: RectInfo };

const RELEASES_URL = "https://github.com/harmonica80/captureflow/releases";
const LATEST_RELEASE_API =
  "https://api.github.com/repos/harmonica80/captureflow/releases/latest";
type Language = "zh-TW" | "en";
type UpdateStatus = "idle" | "checking" | "current" | "platformUnavailable" | "error";


const copy = {
  "zh-TW": {
    title: "擷圖與標註工作區", theme: "色系主題", light: "淺色", dark: "深色",
    create: "建立擷圖", createHelp: "桌面模式只負責選取範圍；完成後會自動回到右側編輯器。",
    select: "框選螢幕範圍", selecting: "框選中…", openProject: "開啟 JSON 專案",
    repeatArea: "重複歷史擷取範圍", repeating: "擷取中…",
    repeatHelp: "點選縮圖以顯示原本的框選範圍，調整後再確認擷取。",
    repeatEmpty: "尚無可重複擷取的範圍，請先完成一次螢幕擷取。",
    repeatLoading: "正在載入歷史範圍…", repeatError: "無法載入歷史範圍，請關閉後重試。",
    history: "歷史擷圖記錄", captureItem: "擷圖", monitors: "擷取整個螢幕", screen: "螢幕", current: "目前圖片",
    preferences: "偏好設定", shortcut: "快捷鍵", globalShortcut: "全域框選快捷鍵", apply: "套用", reset: "預設",
    historyCount: "保留記錄數量", clearHistory: "清除歷史擷圖記錄", saveImage: "圖片儲存",
    saveFolder: "預設儲存圖檔資料夾", chooseFolder: "選擇資料夾…", startup: "系統啟動時自動執行",
    language: "介面語言", traditionalChinese: "繁體中文", english: "英文", savePreferences: "儲存偏好設定",
    emptyTitle: "尚未載入擷圖", emptyHelp: "可從左側框選螢幕、選擇螢幕，或直接開啟以前的 JSON 專案。",
    start: "開始框選", closeTitle: "關閉 CaptureFlow", closeQuestion: "您要最小化視窗還是結束應用程式？",
    minimize: "最小化視窗", quit: "結束應用程式", cancel: "取消", deleteHistory: "刪除這筆記錄", deleteHistoryConfirm: "確定要刪除這筆擷圖歷史及其自動儲存檔案嗎？",
    checkUpdates: "檢查更新", currentVersion: "目前版本", check: "檢查", checking: "檢查中…",
    noMacUpdate: "目前沒有 Mac 正式更新，請使用提供的測試版下載連結。",
    upToDate: "目前已是最新版本。", updateFailed: "目前無法檢查更新，請稍後再試。",
    newVersion: "已有新版本", viewVersion: "查看新版",
  },
  en: {
    title: "Screenshot & Annotation Workspace", theme: "Theme", light: "Light", dark: "Dark",
    create: "New Capture", createHelp: "Select on the desktop, then continue editing in this window.",
    select: "Select Screen Area", selecting: "Selecting…", openProject: "Open JSON Project",
    repeatArea: "Repeat a Capture Area", repeating: "Capturing…",
    repeatHelp: "Select a thumbnail to show its original area. Adjust it before confirming the capture.",
    repeatEmpty: "No reusable areas yet. Capture the screen first.",
    repeatLoading: "Loading capture areas…", repeatError: "Could not load capture areas. Close this dialog and try again.",
    history: "Capture History", captureItem: "Capture", monitors: "Capture Full Display", screen: "Display", current: "Current Image",
    preferences: "Preferences", shortcut: "Shortcut", globalShortcut: "Global capture shortcut", apply: "Apply", reset: "Default",
    historyCount: "History limit", clearHistory: "Clear capture history", saveImage: "Image Storage",
    saveFolder: "Default image folder", chooseFolder: "Choose folder…", startup: "Run when Windows starts",
    language: "Language", traditionalChinese: "Traditional Chinese", english: "English", savePreferences: "Save Preferences",
    emptyTitle: "No screenshot loaded", emptyHelp: "Select an area, capture a display, or open an existing JSON project.",
    start: "Start Capture", closeTitle: "Close CaptureFlow", closeQuestion: "Would you like to minimize the window or quit the application?",
    minimize: "Minimize Window", quit: "Quit Application", cancel: "Cancel", deleteHistory: "Delete this entry", deleteHistoryConfirm: "Delete this capture history entry and its auto-saved files?",
    checkUpdates: "Check for Updates", currentVersion: "Current version", check: "Check", checking: "Checking…",
    noMacUpdate: "No Mac release is available. Use the supplied test download.",
    upToDate: "CaptureFlow is up to date.", updateFailed: "Unable to check for updates. Please try again later.",
    newVersion: "New version available", viewVersion: "View Update",
  },
} as const;

export default function App() {
  const [theme, setTheme] = useState<"light" | "dark">(() =>
    localStorage.getItem("captureflow-theme") === "dark" ? "dark" : "light",
  );
  const [selection, setSelection] = useState<SelectionSnapshot | null>(null),
    [objects, setObjects] = useState<AnnotationObject[]>([]),
    [editorKey, setEditorKey] = useState(0);
  const editorRef = useRef<EditorHandle>(null);
  const selectionOrigin = useRef({ x: 0, y: 0 });
  const originalImage = useRef("");
  const [historyProjectPath, setHistoryProjectPath] = useState<string>();
  const transitionQueue = useRef(Promise.resolve());
  const transitionCount = useRef(0);
  const [transitioning, setTransitioning] = useState(false);
  const [monitors, setMonitors] = useState<MonitorInfo[]>([]),
    [history, setHistory] = useState<HistoryEntry[]>([]),
    [historyOpen, setHistoryOpen] = useState(false);
  const repeatDialog = useRef<HTMLDialogElement>(null);
  const repeatCancel = useRef<HTMLButtonElement>(null);
  const [repeatStatus, setRepeatStatus] = useState<"loading" | "ready" | "error">("loading");
  const [settings, setSettings] = useState<SettingsView | null>(null),
    [shortcutDraft, setShortcutDraft] = useState(""),
    [historyLimitDraft, setHistoryLimitDraft] = useState(20),
    [saveDirectoryDraft, setSaveDirectoryDraft] = useState(""),
    [startupDraft, setStartupDraft] = useState(false),
    [languageDraft, setLanguageDraft] = useState<Language>("zh-TW"),
    [version, setVersion] = useState("0.1.0"),
    [updateVersion, setUpdateVersion] = useState(""),
    [updateStatus, setUpdateStatus] = useState<UpdateStatus>("idle");
  const [busy, setBusy] = useState(""),
    [message, setMessage] = useState(""),
    [error, setError] = useState("");
  const [closePrompt, setClosePrompt] = useState(false);
  const language: Language = settings?.language ?? languageDraft;
  const t = copy[language];

  // Serialize document transitions and keep the current editor alive on save failure.
  function withSavedEditor(action: () => void | Promise<void>) {
    transitionCount.current += 1;
    setTransitioning(true);
    const next = transitionQueue.current.then(async () => {
      await editorRef.current?.flush();
      await action();
    });
    transitionQueue.current = next.catch((reason) => {
      setError(`無法完成操作，已保留目前圖片：${reason}`);
    }).finally(() => {
      transitionCount.current -= 1;
      if (!transitionCount.current) setTransitioning(false);
    });
    return transitionQueue.current;
  }

  async function refreshHistory() {
    try {
      setHistory(await invoke<HistoryEntry[]>("list_capture_history"));
      return true;
    } catch (reason) {
      setError(String(reason));
      return false;
    }
  }
  async function openRepeatDialog() {
    setRepeatStatus("loading");
    repeatDialog.current?.showModal();
    repeatCancel.current?.focus();
    setRepeatStatus(await refreshHistory() ? "ready" : "error");
  }
  function receiveSelection(captured: SelectionSnapshot) {
    setHistoryProjectPath(undefined);
    originalImage.current = captured.imagePath;
    selectionOrigin.current = { x: captured.selection.x, y: captured.selection.y };
    setSelection(captured);
    setObjects(captured.objects ?? []);
    setEditorKey((k) => k + 1);
    setMessage(`擷圖已載入編輯器，並加入最近 ${settings?.historyLimit ?? 20} 筆歷史`);
    setError("");
    setTimeout(() => void refreshHistory(), 900);
  }

  async function checkForUpdates(currentVersion = version) {
    setUpdateStatus("checking");
    try {
      const response = await fetch(LATEST_RELEASE_API, {
        cache: "no-store",
        headers: { Accept: "application/vnd.github+json" },
      });
      if (!response.ok) throw new Error(`GitHub returned ${response.status}`);
      const data = await response.json();
      const latest = String(data?.tag_name || "").replace(/^v/, "");
      if (!latest) throw new Error("Latest release did not include a version");
      if (navigator.platform.toLowerCase().includes("mac") && !hasMacApplication(data.assets)) {
        setUpdateVersion("");
        setUpdateStatus("platformUnavailable");
        localStorage.setItem("captureflow-update-check", String(Date.now()));
        return;
      }
      setUpdateVersion(isNewerVersion(latest, currentVersion) ? latest : "");
      setUpdateStatus("current");
      localStorage.setItem("captureflow-update-check", String(Date.now()));
    } catch {
      setUpdateStatus("error");
    }
  }

  useEffect(() => {
    void getVersion()
      .then((value) => {
        setVersion(value);
        document.title = `CaptureFlow ${value}`;
        const last = Number(
          localStorage.getItem("captureflow-update-check") || 0,
        );
        if (Date.now() - last > 86_400_000) {
          void checkForUpdates(value);
        }
      })
      .catch(() => {});
    void invoke<SettingsView>("get_settings")
      .then((value) => {
        setSettings(value);
        setShortcutDraft(value.captureShortcut);
        setHistoryLimitDraft(value.historyLimit);
        setSaveDirectoryDraft(value.defaultSaveDirectory);
        setStartupDraft(value.launchAtStartup);
        setLanguageDraft(value.language);
        document.documentElement.lang = value.language;
      })
      .catch((reason) => setError(String(reason)));
    void invoke<MonitorInfo[]>("list_monitors")
      .then(setMonitors)
      .catch((reason) => setError(String(reason)));
    void refreshHistory();
    const completed = listen<SelectionSnapshot>(
      "captureflow://selection-complete",
      (event) => { void withSavedEditor(() => receiveSelection(event.payload)); },
    );
    const failed = listen<string>("captureflow://selection-error", (event) =>
      setError(event.payload),
    );
    const editSticker = listen<StickerEditRequest>("captureflow://edit-sticker", ({ payload }) =>
      void loadProjectPath(payload.projectPath, false, payload),
    );
    return () => {
      void completed.then((fn) => fn());
      void failed.then((fn) => fn());
      void editSticker.then((fn) => fn());
    };
  }, []);

  useEffect(() => {
    const appWindow = getCurrentWindow();
    const listener = appWindow.onCloseRequested((event) => {
      event.preventDefault();
      repeatDialog.current?.close();
      setClosePrompt(true);
    });
    return () => { void listener.then((unlisten) => unlisten()); };
  }, []);

  async function loadProjectPath(projectPath: string, fromHistory = false, sticker?: StickerEditRequest) {
    return withSavedEditor(async () => {
      setBusy("project");
      setError("");
      try {
        const p = await invoke<Project>("load_annotation_project_from", {
          projectPath,
        });
        if (sticker) await invoke("unpin_sticker", { stickerId: sticker.id });
        const { x, y } = sticker ?? { x: 0, y: 0 };
        originalImage.current = p.sourceImage;
        setHistoryProjectPath(fromHistory ? projectPath : undefined);
        setSelection({
          imagePath: p.sourceImage,
          metadataPath: projectPath,
          selection: { x, y, width: p.canvasWidth, height: p.canvasHeight },
          width: p.canvasWidth,
          height: p.canvasHeight,
        });
        setObjects(p.objects);
        selectionOrigin.current = { x, y };
        setEditorKey((k) => k + 1);
        setMessage("已開啟包含來源圖片的可編輯專案");
        setHistoryOpen(false);
      } catch (reason) {
        setError(String(reason));
      } finally {
        setBusy("");
      }
    });
  }
  async function openProject() {
    try {
      const path = await open({
        title: "開啟 CaptureFlow JSON 專案",
        multiple: false,
        directory: false,
        filters: [{ name: "CaptureFlow JSON 專案", extensions: ["json"] }],
      });
      if (path) await loadProjectPath(path);
    } catch (reason) {
      setError(String(reason));
    }
  }
  async function runCapture(target: CaptureTarget) {
    return withSavedEditor(async () => {
      const { kind } = target;
      const hideWindow = kind !== "monitor";
      const appWindow = getCurrentWindow();
      setBusy(kind === "monitor" ? target.deviceName : kind);
      setError("");
      try {
        if (hideWindow) {
          await appWindow.minimize();
          await new Promise((resolve) => window.setTimeout(resolve, 250));
        }
        const result =
          kind === "area"
            ? await invoke<SelectionSnapshot | null>("select_screen_area")
            : kind === "history"
              ? await invoke<SelectionSnapshot | null>("repeat_history_selection", { selection: target.selection })
              : await invoke<SelectionSnapshot>("capture_monitor", { deviceName: target.deviceName });
        if (result) receiveSelection(result);
      } catch (reason) {
        setError(String(reason));
      } finally {
        try {
          if (hideWindow) {
            await appWindow.unminimize();
            await appWindow.setFocus();
          }
        } finally {
          setBusy("");
        }
      }
    });
  }
  async function copySelection(path?: string) {
    if (!selection) return;
    try {
      const image = await Image.fromPath(path ?? selection.imagePath);
      try {
        await writeImage(image);
      } finally {
        await image.close();
      }
      setMessage("圖片已複製到剪貼簿");
    } catch (reason) {
      setError(String(reason));
    }
  }
  async function saveSelection(path?: string) {
    if (!selection) return;
    try {
      const destination = await save({
        title: "儲存 CaptureFlow 圖片",
        defaultPath: settings?.defaultSaveDirectory
          ? await join(settings.defaultSaveDirectory, "CaptureFlow.png")
          : "CaptureFlow.png",
        filters: [
          { name: "PNG 圖片", extensions: ["png"] },
          { name: "JPEG 圖片", extensions: ["jpg", "jpeg"] },
          { name: "WebP 圖片", extensions: ["webp"] },
        ],
      });
      if (destination) {
        await invoke("export_selection", {
          imagePath: path ?? selection.imagePath,
          destination,
        });
        setMessage(`已儲存：${destination}`);
      }
    } catch (reason) {
      setError(String(reason));
    }
  }
  async function openSticker(imagePath: string, document: EditableStickerDocument) {
    if (!selection) return;
    try {
      const stickerId = await invoke<number>("open_sticker", {
        imagePath,
        x: selection.selection.x,
        y: selection.selection.y,
        document,
        stickerId: selection.stickerId,
      });
      setSelection((current) => current?.metadataPath === selection.metadataPath ? { ...current, stickerId } : current);
      setMessage(selection.stickerId ? "已更新置頂貼圖" : "已建立置頂貼圖");
    } catch (reason) {
      if (String(reason).includes("這張貼圖已關閉")) {
        setSelection((current) => current?.metadataPath === selection.metadataPath ? { ...current, stickerId: undefined } : current);
      }
      setError(String(reason));
    }
  }
  async function applyShortcut(shortcut: string) {
    try {
      const updated = await invoke<SettingsView>("update_capture_shortcut", {
        shortcut,
      });
      setSettings(updated);
      setShortcutDraft(updated.captureShortcut);
      setMessage(`快捷鍵已更新為 ${updated.captureShortcut}`);
    } catch (reason) {
      setError(String(reason));
    }
  }

  async function chooseSaveDirectory() {
    const directory = await open({ title: "選擇預設圖檔資料夾", directory: true, multiple: false });
    if (directory) setSaveDirectoryDraft(directory);
  }
  async function applyPreferences() {
    try {
      const updated = await invoke<SettingsView>("update_preferences", {
        historyLimit: historyLimitDraft,
        defaultSaveDirectory: saveDirectoryDraft,
        launchAtStartup: startupDraft,
        language: languageDraft,
      });
      setSettings(updated);
      setLanguageDraft(updated.language);
      setStartupDraft(updated.launchAtStartup);
      document.documentElement.lang = updated.language;
      await refreshHistory();
      setMessage("偏好設定已儲存");
      setError("");
    } catch (reason) { setError(String(reason)); }
  }
  async function clearHistory() {
    const confirmed = await ask(language === "en"
      ? "Delete all capture history and its auto-saved images? The current image will close. Manually saved projects and exported images are kept."
      : "確定清除全部歷史擷圖及其自動儲存圖片？目前圖片將一併關閉。手動另存的專案及匯出圖片會保留。", {
      title: language === "en" ? "Clear capture history" : "清除歷史擷圖記錄",
      kind: "warning", okLabel: language === "en" ? "Clear all" : "清除全部", cancelLabel: t.cancel,
    });
    if (!confirmed) return;
    return withSavedEditor(async () => {
      try {
        setSelection(null);
        setObjects([]);
        await invoke("clear_capture_history");
        setHistory([]);
        setMessage("歷史擷圖記錄已清除；手動另存的專案不受影響");
        setError("");
      } catch (reason) { setError(`清除未完成：${reason}`); await refreshHistory(); }
    });
  }
  async function deleteHistoryEntry(item: HistoryEntry) {
    if (!await ask(t.deleteHistoryConfirm, { title: t.deleteHistory, kind: "warning", okLabel: t.deleteHistory, cancelLabel: t.cancel })) return;
    return withSavedEditor(async () => {
      try {
        await invoke("delete_capture_history_entry", { projectPath: item.projectPath });
        setHistory((entries) => entries.filter((entry) => entry.projectPath !== item.projectPath));
        if (selection?.metadataPath === item.projectPath || selection?.imagePath === item.imagePath || originalImage.current === item.imagePath) {
          setSelection(null);
          setObjects([]);
          setEditorKey((key) => key + 1);
        }
        setMessage(t.deleteHistory);
        setError("");
      } catch (reason) {
        setError(String(reason));
      }
    });
  }
  async function revealCurrentImage() {
    if (!selection) return;
    try { await invoke("reveal_file", { imagePath: selection.imagePath }); }
    catch (reason) { setError(String(reason)); }
  }

  const repeatableHistory = history.filter((item) => item.selection);
  return (
    <main className={`app-shell workspace-shell theme-${theme}`}>
      {navigator.platform.toLowerCase().includes("mac") && <p style={{color: "#ffffff", background: "#14261e", padding: "10px 12px"}}>Mac 完整功能測試版：首次使用請允許螢幕錄製；長截圖另需輔助使用權限。</p>}
      <header className="app-header">
        <div>
          <span className="eyebrow">CAPTUREFLOW</span>
          <h1>{t.title}</h1>
        </div>
        <div className="header-controls">
          <label className="theme-picker">{t.theme}<select value={theme} onChange={(event) => { const value = event.target.value as "light" | "dark"; setTheme(value); localStorage.setItem("captureflow-theme", value); }}><option value="light">{t.light}</option><option value="dark">{t.dark}</option></select></label>
          <div className="header-shortcut"><span>CaptureFlow {version}</span><strong>{settings?.captureShortcut ?? "Alt+Shift+A"}</strong></div>
        </div>
      </header>
      <div className="workspace-layout" inert={transitioning || closePrompt} aria-busy={transitioning}>
        <aside className="capture-sidebar" aria-label="擷取控制">
          <section className="sidebar-card">
            <h2>{t.create}</h2>
            <p>{t.createHelp}</p>
            <button
              className="capture-button primary"
              onClick={() => runCapture({ kind: "area" })}
              disabled={!!busy}
            >
              {busy === "area" ? t.selecting : t.select}
            </button>
            <button
              type="button"
              className="capture-button repeat-area-button"
              aria-haspopup="dialog"
              onClick={() => void openRepeatDialog()}
              disabled={!!busy}
            >
              {busy === "history" ? t.repeating : t.repeatArea}
            </button>
            <button
              className="capture-button"
              onClick={openProject}
              disabled={!!busy}
            >
              {t.openProject}
            </button>
            <button
              className="capture-button history-toggle"
              onClick={() => { setHistoryOpen((v) => !v); void refreshHistory(); }}
              aria-expanded={historyOpen}
            >
              <span aria-hidden="true">{historyOpen ? "▼" : "▶"}</span>
              {t.history} ({history.length})
            </button>
            {historyOpen && <div className="history-card">
              <h3>最近 {settings?.historyLimit ?? 20} 筆</h3>
              {history.length === 0 ? (
                <p>尚無擷圖歷史。</p>
              ) : (
                history.map((item, index) => {
                  const capturedAt = new Date(item.createdAtUnixMs);
                  return <div className="history-entry-row" key={item.projectPath}>
                    <button
                      className="history-entry"
                      onClick={() => loadProjectPath(item.projectPath, true)}
                      title={capturedAt.toLocaleString(language)}
                    >
                      {item.thumbnailDataUrl ? (
                        <img src={item.thumbnailDataUrl} alt="" loading="lazy" />
                      ) : (
                        <span className="history-thumbnail-placeholder" aria-hidden="true">▧</span>
                      )}
                      <span className="history-entry-details">
                        <strong>{t.captureItem} {index + 1}</strong>
                        <small>{item.canvasWidth} × {item.canvasHeight}</small>
                        <time dateTime={capturedAt.toISOString()}>
                          {capturedAt.toLocaleDateString(language)}<br />
                          {capturedAt.toLocaleTimeString(language, { hour: "2-digit", minute: "2-digit", second: "2-digit" })}
                        </time>
                      </span>
                    </button>
                    <button
                      type="button"
                      className="history-delete"
                      onClick={() => void deleteHistoryEntry(item)}
                      title={t.deleteHistory}
                      aria-label={`${t.deleteHistory}：${t.captureItem} ${index + 1}`}
                    >
                      X
                    </button>
                  </div>;
                })
              )}
            </div>}
          </section>
          <section className="sidebar-card monitor-card">
            <h2>{t.monitors}</h2>
            <div className="monitor-buttons">
              {navigator.platform.toLowerCase().includes("mac") && <button onClick={() => runCapture({kind: "monitor", deviceName: "virtual-desktop"})} disabled={!!busy}>{language === "en" ? "All displays" : "全部螢幕"}</button>}

              {monitors.map((monitor, index) => (
                <button
                  key={monitor.deviceName}
                  onClick={() => runCapture({ kind: "monitor", deviceName: monitor.deviceName })}
                  disabled={!!busy}
                  title={monitor.deviceName}
                >
                  {t.screen} {index + 1}
                </button>
              ))}
            </div>
          </section>
          {selection && (
            <button className="sidebar-card current-image-card" onClick={revealCurrentImage} title={navigator.platform.toLowerCase().includes("mac") ? "在 Finder 顯示目前圖片" : "在檔案總管顯示目前圖片"}>
              <span>{t.current}</span>
              <strong>
                {selection.width} × {selection.height}
              </strong>
              <small title={selection.imagePath}>{selection.imagePath}</small>
            </button>
          )}
          {settings && (
            <details className="sidebar-card settings-card">
              <summary>{t.preferences}</summary>
              <h3>{t.shortcut}</h3>
              <label htmlFor="capture-shortcut">{t.globalShortcut}</label>
              <input
                id="capture-shortcut"
                value={shortcutDraft}
                onChange={(e) => setShortcutDraft(e.target.value)}
              />
              <div className="compact-actions">
                <button
                  className="capture-button primary"
                  onClick={() => applyShortcut(shortcutDraft)}
                >
                  {t.apply}
                </button>
                <button
                  className="capture-button"
                  onClick={() => applyShortcut(settings.defaultShortcut)}
                >
                  {t.reset}
                </button>
              </div>
              <h3>{t.history}</h3>
              <label htmlFor="history-limit">{t.historyCount}</label>
              <input id="history-limit" type="number" min="1" max="100" value={historyLimitDraft} onChange={(event) => setHistoryLimitDraft(Number(event.target.value))}/>
              <button className="capture-button danger" onClick={clearHistory}>{t.clearHistory}</button>
              <h3>{t.saveImage}</h3>
              <label>{t.saveFolder}</label>
              <button className="folder-picker" onClick={chooseSaveDirectory} title={saveDirectoryDraft || t.chooseFolder}>{saveDirectoryDraft || t.chooseFolder}</button>
              <label className="check-setting"><input type="checkbox" checked={startupDraft} onChange={(event) => setStartupDraft(event.target.checked)} />{navigator.platform.toLowerCase().includes("mac") && language === "en" ? "Open at login" : t.startup}</label>
              <label htmlFor="language-setting">{t.language}</label>
              <select id="language-setting" value={languageDraft} onChange={(event) => setLanguageDraft(event.target.value as Language)}>
                <option value="zh-TW">{t.traditionalChinese}</option>
                <option value="en">{t.english}</option>
              </select>
              <button className="capture-button primary" onClick={() => void withSavedEditor(applyPreferences)}>{t.savePreferences}</button>
            </details>
          )}
          {(message || error) && (
            <section
              className={`sidebar-notice ${error ? "error" : ""}`}
              role={error ? "alert" : "status"}
            >
              <strong>{error ? "發生錯誤" : "目前狀態"}</strong>
              <span>{error || message}</span>
            </section>
          )}
        </aside>
        <section className="editor-workspace" aria-label="圖片編輯工作區">
          {selection ? (
            <AnnotationEditor
              ref={editorRef}
              historyProjectPath={historyProjectPath}
              key={editorKey}
              imagePath={selection.imagePath}
              width={selection.width}
              height={selection.height}
              initialObjects={objects}
              onCopy={copySelection}
              onSave={saveSelection}
              onSticker={openSticker}
              editingSticker={selection.stickerId !== undefined}
              onDocumentChange={(result) => {
                setSelection((current) =>
                  current
                    ? {
                        ...current,
                        imagePath: result.imagePath,
                        width: result.width,
                        height: result.height,
                        selection: {
                          x: selectionOrigin.current.x + result.offsetX,
                          y: selectionOrigin.current.y + result.offsetY,
                          width: result.width,
                          height: result.height,
                        },
                      }
                    : current,
                );
                setObjects(result.objects);
              }}
              onClose={() => void withSavedEditor(() => { setSelection(null); setObjects([]); })}
              onStatus={(status, isError) => {
                isError
                  ? (setError(status), setMessage(""))
                  : (setMessage(status), setError(""));
              }}
              language={language}
            />
          ) : (
            <div className="empty-workspace">
              <div className="empty-icon">＋</div>
              <h2>{t.emptyTitle}</h2>
              <p>{t.emptyHelp}</p>
              <button
                className="capture-button primary"
                onClick={() => runCapture({ kind: "area" })}
              >
                {t.start}
              </button>
            </div>
          )}
        </section>
      </div>
      <footer className="app-footer">
        <div className="footer-links">
          <span>述文老師開發</span>
          <a
            href="https://harmonica80.blogspot.com/"
            target="_blank"
            rel="noreferrer"
          >
            述文老師部落格
          </a>
          <a
            href="https://github.com/harmonica80/captureflow"
            target="_blank"
            rel="noreferrer"
          >
            CaptureFlow GitHub 專案
          </a>
        </div>
        <div className={`footer-version ${updateVersion ? "has-update" : ""}`}>
          <strong>{t.currentVersion}：v{version}</strong>
          <span className="footer-version-status" role="status" aria-live="polite">
            {updateVersion
              ? `${t.newVersion}：v${updateVersion}`
              : updateStatus === "checking"
                ? t.checking
                : updateStatus === "platformUnavailable"
                  ? t.noMacUpdate
                  : updateStatus === "current"
                  ? t.upToDate
                  : updateStatus === "error"
                    ? t.updateFailed
                    : ""}
          </span>
          <span className="footer-version-actions">
            {updateVersion && (
              <a
                href={`${RELEASES_URL}/tag/v${updateVersion}`}
                target="_blank"
                rel="noreferrer"
              >
                {t.viewVersion} v{updateVersion}
              </a>
            )}
            <button
              type="button"
              onClick={() => void checkForUpdates()}
              disabled={updateStatus === "checking"}
            >
              <span aria-hidden="true">↻</span>{" "}
              {updateStatus === "checking" ? t.checking : t.check}
            </button>
          </span>
        </div>
      </footer>
      <dialog
        ref={repeatDialog}
        className="close-dialog repeat-area-dialog"
        aria-labelledby="repeat-area-title"
        onKeyDown={(event) => event.stopPropagation()}
      >
        <h2 id="repeat-area-title">{t.repeatArea}</h2>
        <p>{t.repeatHelp}</p>
        {repeatStatus === "loading" ? <p role="status">{t.repeatLoading}</p>
          : repeatStatus === "error" ? <p role="alert">{t.repeatError}</p>
            : repeatableHistory.length === 0 ? <p role="status">{t.repeatEmpty}</p>
              : <div className="repeat-area-grid">
                {repeatableHistory.map((item) => {
                  const range = item.selection;
                  if (!range) return null;
                  const thumbnail = item.rangeThumbnailDataUrl ?? item.thumbnailDataUrl;
                  const capturedAt = new Date(item.createdAtUnixMs);
                  return <button
                    key={item.projectPath}
                    type="button"
                    className="capture-button repeat-area-card"
                    onClick={() => {
                      repeatDialog.current?.close();
                      void runCapture({ kind: "history", selection: range });
                    }}
                  >
                    {thumbnail ? <img src={thumbnail} alt="" loading="lazy" />
                      : <span className="history-thumbnail-placeholder" aria-hidden="true">▧</span>}
                    <strong>{range.width} × {range.height} px</strong>
                    <span>X {range.x} · Y {range.y}</span>
                    <time dateTime={capturedAt.toISOString()}>{capturedAt.toLocaleString(language)}</time>
                  </button>;
                })}
              </div>}
        <button ref={repeatCancel} type="button" className="capture-button repeat-area-cancel" onClick={() => repeatDialog.current?.close()}>{t.cancel}</button>
      </dialog>
      {closePrompt && (
        <div className="close-dialog-backdrop" role="presentation">
          <section className="close-dialog" role="dialog" aria-modal="true" aria-labelledby="close-dialog-title">
            <h2 id="close-dialog-title">{t.closeTitle}</h2>
            <p>{t.closeQuestion}</p>
            {error && <p className="settings-error" role="alert">{error}</p>}
            <div className="close-dialog-actions">
              <button type="button" disabled={transitioning} onClick={() => void withSavedEditor(async () => { setClosePrompt(false); await getCurrentWindow().hide(); })}>{t.minimize}</button>
              <button type="button" disabled={transitioning} onClick={() => void withSavedEditor(async () => { await getCurrentWindow().destroy(); })}>{t.quit}</button>
              <button type="button" autoFocus disabled={transitioning} onClick={() => setClosePrompt(false)}>{t.cancel}</button>
            </div>
          </section>
        </div>
      )}
    </main>
  );
}
