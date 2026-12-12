import { test, expect, type Page } from "@playwright/test";

// Real React/Canvas interaction with deterministic native I/O. Portable QA is separate.
test.beforeEach(async ({ page }) => {
  await page.addInitScript(() => {
    const w = window as any;
    let id = 0;
    const callbacks = new Map();
    const listeners = new Map();
    const images = new Map([["capture.png", { width: 600, height: 400 }]]);
    const resources = new Map();
    w.qa = { calls: [], saved: [], history: [], failSave: false, failRepeat: false, cancelRepeat: false, confirm: false, saveDelay: 0, activeWrites: 0, maxWrites: 0 };
    localStorage.setItem("captureflow-update-check", String(Date.now()));
    w.qa.emit = (event: string, payload?: unknown) => {
      for (const [key, value] of listeners) if (value.event === event) callbacks.get(value.handler)?.({ event, id: key, payload });
    };
    w.__TAURI_EVENT_PLUGIN_INTERNALS__ = { unregisterListener: (_: string, key: number) => listeners.delete(key) };
    w.__TAURI_INTERNALS__ = {
      metadata: { currentWindow: { label: "main" } },
      transformCallback: (fn: any) => { callbacks.set(++id, fn); return id; },
      invoke: async (command: string, args: any = {}) => {
        w.qa.calls.push({ command, args });
        switch (command) {
          case "plugin:app|version": return "0.5.23";
          case "get_settings": return { captureShortcut: "Alt+Shift+A", historyLimit: 20, language: "zh-TW", defaultSaveDirectory: "", launchAtStartup: false };
          case "list_monitors": return [{ deviceName: "DISPLAY1" }];
          case "list_capture_history": return w.qa.history;
          case "load_annotation_project_from": {
            if (args.projectPath === "pinned.captureflow.json") return w.qa.stickerDocument;
            const saved = w.qa.saved.at(-1);
            return { sourceImage: saved.imagePath, canvasWidth: saved.canvasWidth, canvasHeight: saved.canvasHeight, objects: saved.objects };
          }
          case "plugin:event|listen": listeners.set(++id, args); return id;
          case "plugin:event|unlisten": return;
          case "capture_monitor":
          case "select_screen_area": return { imagePath: "capture.png", metadataPath: "capture.json", width: 600, height: 400, selection: { x: -600, y: 0, width: 600, height: 400 } };
          case "repeat_history_selection": {
            if (w.qa.failRepeat) throw new Error("擷取範圍已超出目前螢幕，請重新框選。");
            if (w.qa.cancelRepeat) return null;
            const selection = { ...args.selection, x: args.selection.x + 20, width: args.selection.width - 10 };
            const { width, height } = selection;
            images.set("repeat.png", { width, height });
            return { imagePath: "repeat.png", metadataPath: "repeat.json", width, height, selection };
          }
          case "plugin:image|from_path": resources.set(++id, images.get(args.path)); return id;
          case "plugin:image|rgba": {
            const size = resources.get(args.rid);
            return new Array(size.width * size.height * 4).fill(255);
          }
          case "plugin:resources|close": return;
          case "auto_save_annotation_project":
            w.qa.activeWrites++;
            w.qa.maxWrites = Math.max(w.qa.maxWrites, w.qa.activeWrites);
            await new Promise(resolve => setTimeout(resolve, w.qa.saveDelay));
            w.qa.activeWrites--;
            if (w.qa.failSave) throw new Error("simulated disk failure");
            w.qa.saved.push(structuredClone(args));
            return "history/capture.captureflow.json";
          case "save_composited_image": {
            const path = `crop-${++id}.png`;
            images.set(path, { width: args.width, height: args.height });
            return path;
          }
          case "open_sticker":
            w.qa.stickerDocument = structuredClone(args.document);
            return args.stickerId ?? 812;
          case "unpin_sticker": return;
          case "plugin:dialog|message": return args.buttons.OkCancelCustom[w.qa.confirm ? 0 : 1];
          case "clear_capture_history": return;
          case "plugin:window|minimize":
          case "plugin:window|unminimize":
          case "plugin:window|set_focus":
          case "plugin:window|hide":
          case "plugin:window|destroy": return;
          default: throw new Error(`Unmocked native command: ${command}`);
        }
      },
    };
  });
  await page.goto("/");
  await page.getByRole("button", { name: "螢幕 1", exact: true }).click();
  await expect(page.locator(".annotation-editor")).toHaveAttribute("aria-busy", "false");
});

async function draw(page: Page, x = 0.2, y = 0.2) {
  await page.getByRole("button", { name: "矩形", exact: true }).click();
  const box = (await page.locator(".annotation-stage svg").boundingBox())!;
  await page.mouse.move(box.x + box.width * x, box.y + box.height * y);
  await page.mouse.down();
  await page.mouse.move(box.x + box.width * (x + 0.15), box.y + box.height * (y + 0.15));
  await page.mouse.up();
}

test("number shapes share a sequence and center their visible digits", async ({ page }) => {
  await page.evaluate(() => (window as any).qa.emit("captureflow://selection-complete", {
    imagePath: "capture.png", metadataPath: "capture.json", width: 600, height: 400,
    selection: { x: 0, y: 0, width: 600, height: 400 },
    objects: [
      { id: "legacy", type: "number", x: 80, y: 80, number: 1, size: 64, color: "#ff3b30", strokeWidth: 1 },
      { id: "native", type: "number", shape: "roundedRectangle", x: 200, y: 80, number: 26, size: 64, color: "#ff3b30", strokeWidth: 1 },
    ],
  }));
  const legacy = page.locator('[data-object-id="legacy"]');
  const native = page.locator('[data-object-id="native"]');
  await expect(legacy.locator("circle")).toBeVisible();
  await expect(native.locator("rect").first()).toHaveAttribute("rx", "14.08");
  for (const badge of [legacy, native]) {
    const offset = await badge.evaluate(async (group) => {
      const shape = group.firstElementChild as SVGGraphicsElement;
      const box = shape.getBBox();
      const svg = document.createElementNS("http://www.w3.org/2000/svg", "svg");
      svg.setAttribute("width", "128");
      svg.setAttribute("height", "128");
      svg.setAttribute("viewBox", `${box.x + box.width / 2 - 64} ${box.y + box.height / 2 - 64} 128 128`);
      svg.append(group.cloneNode(true));
      const image = new Image();
      image.src = "data:image/svg+xml," + encodeURIComponent(new XMLSerializer().serializeToString(svg));
      await image.decode();
      const canvas = document.createElement("canvas");
      canvas.width = canvas.height = 128;
      const ctx = canvas.getContext("2d")!;
      ctx.drawImage(image, 0, 0);
      const { data } = ctx.getImageData(0, 0, 128, 128);
      let left = 128, right = -1, top = 128, bottom = -1;
      for (let y = 32; y < 96; y++) {
        for (let x = 32; x < 96; x++) {
          const i = (y * 128 + x) * 4;
          if (data[i + 3] < 250 || data[i] > 100 || data[i + 1] > 50 || data[i + 2] > 50) continue;
          left = Math.min(left, x);
          right = Math.max(right, x);
          top = Math.min(top, y);
          bottom = Math.max(bottom, y);
        }
      }
      return { width: right - left + 1, x: (left + right + 1) / 2 - 64, y: (top + bottom + 1) / 2 - 64 };
    });
    expect(offset.width).toBeGreaterThan(5);
    expect(Math.abs(offset.x)).toBeLessThanOrEqual(2);
    expect(Math.abs(offset.y)).toBeLessThanOrEqual(2);
  }
  const circleTool = page.getByRole("button", { name: "序號", exact: true });
  expect(await circleTool.evaluate(button => button.nextElementSibling?.getAttribute("aria-label"))).toBe("圓角矩形編號");
  await page.getByRole("button", { name: "圓角矩形編號" }).click();
  const box = (await page.locator(".annotation-stage svg").boundingBox())!;
  await page.mouse.click(box.x + box.width * 0.5, box.y + box.height * 0.5);
  const added = page.locator("[data-object-id]").last();
  await expect(added.locator("text")).toHaveText("27");
  await expect(added.locator("rect").first()).toHaveAttribute("rx", "8.8");
  await page.getByRole("spinbutton", { name: "修改序號" }).fill("33");
  await expect(added.locator("text")).toHaveText("33");
  await expect.poll(() => page.evaluate(() => (window as any).qa.saved.at(-1)?.objects.at(-1))).toMatchObject({
    type: "number", shape: "roundedRectangle", number: 33,
  });
});

test("crop undo/redo restores source, latest annotations and preceding edit history", async ({ page }) => {
  await draw(page);
  await page.getByRole("button", { name: "裁切", exact: true }).click();
  const box = (await page.locator(".annotation-stage svg").boundingBox())!;
  await page.mouse.move(box.x + box.width * 0.1, box.y + box.height * 0.1);
  await page.mouse.down();
  await page.mouse.move(box.x + box.width * 0.8, box.y + box.height * 0.8);
  await page.mouse.up();
  await page.getByRole("button", { name: "套用裁切", exact: true }).click();
  await expect(page.locator(".annotation-editor")).toHaveAttribute("aria-busy", "false");
  await expect(page.locator("[data-object-id]")).toHaveCount(1);
  const cropped = await page.locator(".current-image-card strong").innerText();
  expect(cropped).not.toBe("600 × 400");
  await page.getByRole("button", { name: "復原", exact: true }).click();
  await expect(page.locator(".current-image-card strong")).toHaveText("600 × 400");
  await expect(page.locator("[data-object-id]")).toHaveCount(1);
  await page.getByRole("button", { name: "復原", exact: true }).click();
  await expect(page.locator("[data-object-id]")).toHaveCount(0);
  await page.getByRole("button", { name: "重做", exact: true }).click();
  await expect(page.locator("[data-object-id]")).toHaveCount(1);
  await page.getByRole("button", { name: "重做", exact: true }).click();
  await expect(page.locator(".current-image-card strong")).toHaveText(cropped);
  await expect(page.locator("[data-object-id]")).toHaveCount(1);
  await page.getByRole("button", { name: "關閉圖片", exact: true }).click();
  await expect(page.locator(".annotation-editor")).toHaveCount(0);
  expect(await page.evaluate(() => (window as any).qa.saved.at(-1).historyImagePath)).toBe("capture.png");
  await page.evaluate(() => {
    const qa = (window as any).qa, saved = qa.saved.at(-1);
    qa.history = [{ projectPath: "history/capture.captureflow.json", imagePath: saved.imagePath,
      createdAtUnixMs: Date.now(), canvasWidth: saved.canvasWidth, canvasHeight: saved.canvasHeight }];
  });
  await page.locator(".history-toggle").click();
  await page.locator(".history-entry").click();
  await expect(page.locator("[data-object-id]")).toHaveCount(1);
  await page.getByRole("button", { name: "關閉圖片", exact: true }).click();
  await expect(page.locator(".annotation-editor")).toHaveCount(0);
  expect(await page.evaluate(() => (window as any).qa.saved.at(-1).historyProjectPath)).toBe("history/capture.captureflow.json");
});

test("closing immediately flushes the latest edit before unmount", async ({ page }) => {
  await draw(page);
  await page.getByRole("button", { name: "關閉圖片", exact: true }).click();
  await expect(page.locator(".annotation-editor")).toHaveCount(0);
  expect(await page.evaluate(() => (window as any).qa.saved.at(-1).objects.length)).toBe(1);
});

test("save failure prevents closing and offers retry", async ({ page }) => {
  await page.evaluate(() => { (window as any).qa.failSave = true; });
  await draw(page);
  await page.getByRole("button", { name: "關閉圖片", exact: true }).click();
  await expect(page.getByRole("button", { name: "重試保存" })).toBeVisible();
  await expect(page.locator("[data-object-id]")).toHaveCount(1);
  await page.evaluate(() => { (window as any).qa.failSave = false; });
  await page.getByRole("button", { name: "重試保存" }).click();
  await expect(page.locator(".autosave-status")).toContainText("已儲存");
  await page.getByRole("button", { name: "關閉圖片", exact: true }).click();
  await expect(page.locator(".annotation-editor")).toHaveCount(0);
});

test("Backspace, Delete and Ctrl+Z in settings do not edit selected objects", async ({ page }) => {
  await draw(page);
  await page.getByText("偏好設定", { exact: true }).click();
  const input = page.locator("#capture-shortcut");
  await input.fill("Alt+Shift+AB");
  await input.press("Backspace");
  await expect(input).toHaveValue("Alt+Shift+A");
  await input.press("Delete");
  await input.press("Control+z");
  await expect(page.locator("[data-object-id]")).toHaveCount(1);
  await page.getByRole("button", { name: "復原", exact: true }).click();
  await expect(page.locator("[data-object-id]")).toHaveCount(0);
});

test("clear history cancellation keeps editor; confirmation closes after save", async ({ page }) => {
  await draw(page);
  await page.getByText("偏好設定", { exact: true }).click();
  await page.getByRole("button", { name: "清除歷史擷圖記錄", exact: true }).click();
  await expect(page.locator("[data-object-id]")).toHaveCount(1);
  expect(await page.evaluate(() => (window as any).qa.calls.some((c: any) => c.command === "clear_capture_history"))).toBe(false);
  await page.evaluate(() => { (window as any).qa.confirm = true; });
  await page.getByRole("button", { name: "清除歷史擷圖記錄", exact: true }).click();
  await expect(page.locator(".annotation-editor")).toHaveCount(0);
  expect(await page.evaluate(() => (window as any).qa.saved.at(-1).objects.length)).toBe(1);
});

test("the close dialog keeps three buttons in one row and quit awaits the latest save", async ({ page }) => {
  await draw(page);
  await page.setViewportSize({ width: 360, height: 740 });
  await page.evaluate(() => { (window as any).qa.emit("tauri://close-requested"); });
  const dialog = page.getByRole("dialog", { name: "關閉 CaptureFlow" });
  await expect(dialog.getByRole("button", { name: "取消", exact: true })).toBeFocused();
  const actions = await dialog.getByRole("button").evaluateAll((buttons) =>
    buttons.map(button => { const rect = button.getBoundingClientRect(); return { top: rect.top, left: rect.left, right: rect.right }; }));
  expect(actions).toHaveLength(3);
  expect(actions.every(button => button.top === actions[0].top)).toBe(true);
  expect(actions[2].right).toBeLessThan(360);
  await page.getByRole("button", { name: "結束應用程式", exact: true }).click();
  await expect.poll(() => page.evaluate(() => (window as any).qa.calls.at(-1).command)).toBe("plugin:window|destroy");
  expect(await page.evaluate(() => (window as any).qa.saved.at(-1).objects.length)).toBe(1);
});

test("both new number shapes default to white text", async ({ page }) => {
  const stages = page.locator(".annotation-stage svg");
  for (const [index, name] of ["序號", "圓角矩形編號"].entries()) {
    await page.getByRole("button", { name, exact: true }).click();
    await expect(page.getByLabel("文字色", { exact: true })).toHaveValue("#ffffff");
    const box = (await stages.boundingBox())!;
    await page.mouse.click(box.x + box.width * (0.3 + index * 0.3), box.y + box.height * 0.5);
    const badge = page.locator('[data-object-type="number"]').nth(index);
    await expect(badge.locator("text")).toHaveText(String(index + 1));
    await expect(badge.locator("text")).toHaveAttribute("fill", "#ffffff");
  }
  await expect.poll(() => page.evaluate(() => (window as any).qa.saved.at(-1)?.objects))
    .toMatchObject([{ shape: "circle", labelColor: "#ffffff" }, { shape: "roundedRectangle", labelColor: "#ffffff" }]);
});

test("a number retains explicitly chosen colors even when both are identical", async ({ page }) => {
  await page.getByRole("button", { name: "圓角矩形編號", exact: true }).click();
  const background = page.getByLabel("背景色", { exact: true });
  const foreground = page.getByLabel("文字色", { exact: true });
  await background.fill("#ffff00");
  await foreground.fill("#000080");
  const box = (await page.locator(".annotation-stage svg").boundingBox())!;
  await page.mouse.click(box.x + box.width * 0.5, box.y + box.height * 0.5);
  const badge = page.locator('[data-object-type="number"]');
  await expect(badge.locator("rect").first()).toHaveAttribute("fill", "#ffff00");
  await expect(badge.locator("text")).toHaveAttribute("fill", "#000080");
  await foreground.fill("#ffff00");
  await expect(badge.locator("text")).toHaveAttribute("fill", "#ffff00");
  await expect.poll(() => page.evaluate(() => (window as any).qa.saved.at(-1)?.objects[0]))
    .toMatchObject({ shape: "roundedRectangle", color: "#ffff00", labelColor: "#ffff00" });
  await page.getByRole("button", { name: "套用標註並建立置頂貼圖", exact: true }).click();
  await expect.poll(() => page.evaluate(() => {
    const { qa } = window as any;
    const image = qa.calls.find((call: any) => call.command === "save_composited_image")?.args;
    const marker = qa.stickerDocument?.objects[0];
    if (!image || !marker) return false;
    const x = Math.round(marker.x), y = Math.round(marker.y);
    for (let row = y - 8; row <= y + 8; row++) {
      for (let column = x - 8; column <= x + 8; column++) {
        const i = (row * image.width + column) * 4;
        if (image.rgba[i] !== 255 || image.rgba[i + 1] !== 255 || image.rgba[i + 2] !== 0) return false;
      }
    }
    return true;
  })).toBe(true);
  await page.getByRole("button", { name: "自動文字色", exact: true }).click();
  await expect(badge.locator("text")).toHaveAttribute("fill", "#000000");
  await expect(page.getByRole("alert")).toHaveCount(0);
});

test("light footer links meet project contrast in normal and hover states", async ({ page }) => {
  const link = page.getByRole("link", { name: "述文老師部落格", exact: true });
  for (const hover of [false, true]) {
    if (hover) await link.hover();
    const ratio = await link.evaluate((element) => {
      const luminance = (color: string) => {
        const channels = color.match(/[\d.]+/g)!.slice(0, 3).map(Number).map(c => c / 255).map(c => c <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4);
        return channels[0] * .2126 + channels[1] * .7152 + channels[2] * .0722;
      };
      const fg = luminance(getComputedStyle(element).color);
      const bg = luminance(getComputedStyle(document.querySelector(".app-shell")!).backgroundColor);
      return (Math.max(fg, bg) + .05) / (Math.min(fg, bg) + .05);
    });
    expect(ratio).toBeGreaterThanOrEqual(4.5);
  }
});

test("slow autosave serializes writes and flush includes edits made during a write", async ({ page }) => {
  const result = await page.evaluate(async () => {
    // @ts-expect-error Vite serves this module in the browser.
    const { AutoSaveQueue } = await import("/src/editorSession.ts");
    const written: number[] = [];
    let active = 0, maximum = 0;
    const queue = new AutoSaveQueue(async (value: number) => {
      maximum = Math.max(maximum, ++active);
      await new Promise(resolve => setTimeout(resolve, 40));
      written.push(value);
      active--;
    }, () => {}, 600);
    queue.schedule(1);
    const first = queue.flush();
    queue.schedule(2);
    queue.schedule(3);
    const second = queue.flush();
    await Promise.all([first, second]);
    queue.cancelTimer();
    return { written, maximum };
  });
  expect(result).toEqual({ written: [1, 3], maximum: 1 });
});

test("global capture replacement flushes the previous document", async ({ page }) => {
  await draw(page);
  await page.evaluate(() => (window as any).qa.emit("captureflow://selection-complete", {
    imagePath: "capture.png", metadataPath: "capture.json", width: 600, height: 400,
    selection: { x: 0, y: 0, width: 600, height: 400 },
  }));
  await expect(page.locator("[data-object-id]")).toHaveCount(0);
  expect(await page.evaluate(() => (window as any).qa.saved.some((s: any) => s.objects.length === 1))).toBe(true);
});

test("editing a sticker unpins it and keeps its objects available for a new pin", async ({ page }) => {
  const object = { id: "capture-0", type: "rectangle", x: 60, y: 80, width: 80, height: 60, strokeWidth: 4, color: "#ff3b30", lineStyle: "dashed" };
  await page.evaluate((object) => (window as any).qa.emit("captureflow://selection-complete", {
    imagePath: "capture.png", metadataPath: "capture.json", width: 600, height: 400,
    selection: { x: 120, y: 100, width: 600, height: 400 }, objects: [object], stickerId: 812,
  }), object);
  await expect(page.locator('[data-object-id="capture-0"]')).toBeVisible();
  const update = page.getByRole("button", { name: "更新置頂貼圖", exact: true });
  await update.click();
  await expect.poll(() => page.evaluate(() => (window as any).qa.stickerDocument?.objects)).toEqual([object]);
  await page.getByRole("button", { name: "關閉圖片", exact: true }).click();
  await expect(page.locator(".annotation-editor")).toHaveCount(0);
  await page.evaluate(() => (window as any).qa.emit("captureflow://edit-sticker", { id: 812, projectPath: "pinned.captureflow.json", x: -140, y: 220 }));
  const box = page.locator('[data-object-id="capture-0"]');
  await expect(box).toBeVisible();
  expect(await page.evaluate(() => (window as any).qa.calls.find((call: any) => call.command === "unpin_sticker")?.args)).toEqual({ stickerId: 812 });
  const strokePoint = await box.evaluate((rect) => {
    const point = new DOMPoint(70, 80).matrixTransform((rect as unknown as SVGRectElement).getScreenCTM()!);
    return { x: point.x, y: point.y };
  });
  await page.mouse.click(strokePoint.x, strokePoint.y);
  await page.keyboard.press("Delete");
  await expect(box).toHaveCount(0);
  await page.getByRole("button", { name: "套用標註並建立置頂貼圖", exact: true }).click();
  await expect.poll(() => page.evaluate(() => (window as any).qa.calls.filter((call: any) => call.command === "open_sticker").at(-1)?.args)).toMatchObject({
    x: -140,
    y: 220,
    imagePath: expect.stringMatching(/^crop-/),
    document: { sourceImage: "capture.png", canvasWidth: 600, canvasHeight: 400, objects: [] },
  });
  expect(await page.evaluate(() => (window as any).qa.calls.filter((call: any) => call.command === "open_sticker").at(-1)?.args.stickerId)).toBeUndefined();
});

const savedRange = { x: -300, y: 40, width: 250, height: 150 };

async function seedRepeatHistory(page: Page) {
  await page.evaluate((selection) => {
    const entry = { imagePath: "capture.png", canvasWidth: 600, canvasHeight: 400, createdAtUnixMs: Date.now() };
    const canvas = document.createElement("canvas");
    canvas.width = 50;
    canvas.height = 30;
    const ctx = canvas.getContext("2d")!;
    ctx.fillStyle = "#087346";
    ctx.fillRect(0, 0, 50, 30);
    (window as any).qa.history = [
      { ...entry, projectPath: "range.json", selection, rangeThumbnailDataUrl: canvas.toDataURL() },
      { ...entry, projectPath: "imported.json", selection: null },
    ];
  }, savedRange);
}

test("history picker restores the editor on cancel or failure and opens the adjusted capture", async ({ page }) => {
  await draw(page);
  const trigger = page.getByRole("button", { name: "重複歷史擷取範圍" });
  await trigger.click();
  const dialog = page.getByRole("dialog", { name: "重複歷史擷取範圍" });
  await expect(dialog.getByRole("status")).toHaveText("尚無可重複擷取的範圍，請先完成一次螢幕擷取。");
  await page.keyboard.press("Escape");
  await expect(dialog).toBeHidden();
  await expect(trigger).toBeFocused();
  await seedRepeatHistory(page);
  await page.evaluate(() => { (window as any).qa.failRepeat = true; });
  await trigger.click();
  const tile = dialog.getByRole("button", { name: /250 × 150 px.*X -300 · Y 40/ });
  await expect(dialog.locator(".repeat-area-card")).toHaveCount(1);
  await expect(tile.locator("img")).toBeVisible();
  await dialog.screenshot({ path: "../qa-artifacts/history-repeat-preview.png" });
  await tile.click();
  await expect(page.getByRole("alert")).toContainText("擷取範圍已超出目前螢幕");
  await expect(page.locator("[data-object-id]")).toHaveCount(1);
  await page.evaluate(() => { (window as any).qa.failRepeat = false; (window as any).qa.cancelRepeat = true; });
  await trigger.click();
  await tile.click();
  await expect(trigger).toBeEnabled();
  await expect(page.locator("[data-object-id]")).toHaveCount(1);
  await page.evaluate(() => { (window as any).qa.cancelRepeat = false; });
  await trigger.click();
  await tile.click();
  await expect(page.locator(".annotation-stage canvas").first()).toHaveAttribute("width", "240");
  await expect(page.locator("[data-object-id]")).toHaveCount(0);
  const calls = await page.evaluate(() => (window as any).qa.calls as { command: string; args: unknown }[]);
  const repeat = calls.findIndex(({ command }) => command === "repeat_history_selection");
  expect(calls[repeat].args).toEqual({ selection: savedRange });
  const windowCommands = calls.map(({ command }) => command).filter((command) =>
    ["plugin:window|minimize", "repeat_history_selection", "plugin:window|unminimize"].includes(command),
  );
  const captureSequence = ["plugin:window|minimize", "repeat_history_selection", "plugin:window|unminimize"];
  expect(windowCommands).toEqual([...captureSequence, ...captureSequence, ...captureSequence]);
  expect(calls.slice(0, repeat).some(({ command }) => command === "auto_save_annotation_project")).toBe(true);
  expect(calls.some(({ command }) => command === "load_annotation_project_from")).toBe(false);
});

test("visible interface text meets 4.5:1 in light/dark normal, hover, selected, disabled and error states", async ({ page }) => {
  async function check() {
    const failures = await page.evaluate(() => {
      const rgba = (text: string) => {
        const c = text.match(/[\d.]+/g)!.map(Number);
        return [c[0], c[1], c[2], c[3] ?? 1];
      };
      const blend = (fg: number[], bg: number[]) => [0, 1, 2].map(i => fg[i] * fg[3] + bg[i] * (1 - fg[3])).concat(1);
      const luminance = (c: number[]) => {
        const s = c.slice(0, 3).map(c => c / 255).map(c => c <= .04045 ? c / 12.92 : ((c + .055) / 1.055) ** 2.4);
        return .2126 * s[0] + .7152 * s[1] + .0722 * s[2];
      };
      const failures: unknown[] = [];
      for (const el of document.querySelectorAll<HTMLElement>("body *")) {
        if (el.closest("svg, .annotation-stage, .zoom-minimap") || !el.checkVisibility({ checkOpacity: true, checkVisibilityCSS: true })) continue;
        const text = [...el.childNodes].filter(n => n.nodeType === Node.TEXT_NODE).map(n => n.textContent).join("").trim();
        if (!text || el.getBoundingClientRect().width < 2 || el.getBoundingClientRect().height < 2) continue;
        let bg = [255, 255, 255, 1];
        const ancestors: Element[] = [];
        for (let p: Element | null = el; p; p = p.parentElement) ancestors.unshift(p);
        for (const p of ancestors) bg = blend(rgba(getComputedStyle(p).backgroundColor), bg);
        const fg = blend(rgba(getComputedStyle(el).color), bg);
        const a = luminance(fg), b = luminance(bg);
        const ratio = (Math.max(a, b) + .05) / (Math.min(a, b) + .05);
        if (ratio < 4.5) failures.push({ text: text.slice(0, 50), ratio, color: getComputedStyle(el).color, bg });
      }
      return failures;
    });
    expect(failures).toEqual([]);
  }
  await page.getByText("偏好設定", { exact: true }).click();
  for (const theme of ["light", "dark"]) {
    await page.getByLabel("色系主題").selectOption(theme);
    await check();
    await page.getByRole("button", { name: "開啟 JSON 專案", exact: true }).hover();
    await check();
    await page.getByRole("button", { name: "文字", exact: true }).click();
    await check();
    const repeat = page.getByRole("button", { name: "重複歷史擷取範圍" });
    await repeat.hover();
    await check();
    await repeat.click();
    const picker = page.getByRole("dialog", { name: "重複歷史擷取範圍" });
    await expect(picker.getByText("尚無可重複擷取的範圍", { exact: false })).toBeVisible();
    await check();
    await page.keyboard.press("Escape");
    await seedRepeatHistory(page);
    await repeat.click();
    const card = picker.locator(".repeat-area-card");
    await card.hover();
    await check();
    await page.mouse.down();
    await check();
    await page.mouse.move(0, 0);
    await page.mouse.up();
    await page.keyboard.press("Escape");
    await page.evaluate(() => { (window as any).qa.history = []; });
  }
  await page.evaluate(() => { (window as any).qa.failSave = true; });
  await draw(page);
  await page.getByRole("button", { name: "關閉圖片", exact: true }).click();
  await expect(page.getByRole("button", { name: "重試保存" })).toBeVisible();
  for (const theme of ["light", "dark"]) {
    await page.getByLabel("色系主題").selectOption(theme);
    await check();
  }
  await page.screenshot({ path: "../qa-artifacts/editor-dark-save-error.png", fullPage: true });
});

test("Mac matches the Windows screen buttons, exposes Mac fonts, supports Command undo, and protects text inputs", async ({ page }) => {
  await page.addInitScript(() => Object.defineProperty(navigator, "platform", { value: "MacIntel", configurable: true }));
  await page.reload();
  // The Mac-only "all displays" button was removed so both platforms show the same buttons.
  await expect(page.getByRole("button", { name: "全部螢幕", exact: true })).toHaveCount(0);
  await page.getByRole("button", { name: "螢幕 1", exact: true }).click();
  await expect.poll(() => page.evaluate(() => (window as any).qa.calls.filter((c: any) => c.command === "capture_monitor").at(-1)?.args.deviceName)).toBe("DISPLAY1");
  await expect(page.locator(".annotation-editor")).toHaveAttribute("aria-busy", "false");
  await draw(page);
  await expect(page.locator("[data-object-id]")).toHaveCount(1);
  await page.keyboard.press("Meta+z");
  await expect(page.locator("[data-object-id]")).toHaveCount(0);
  await page.keyboard.press("Meta+Shift+z");
  await expect(page.locator("[data-object-id]")).toHaveCount(1);
  await page.getByRole("button", { name: "文字", exact: true }).click();
  await expect(page.getByRole("combobox", { name: "字型", exact: true }).locator("option").first()).toHaveText("PingFang TC");
  await page.locator(".settings-card summary").click();
  const input = page.locator("#capture-shortcut");
  await input.focus();
  await input.press("Meta+z");
  await expect(page.locator("[data-object-id]")).toHaveCount(1);
});

test("Mac update checks never offer a Windows-only release", async ({ page }) => {
  await page.addInitScript(() => Object.defineProperty(navigator, "platform", { value: "MacIntel", configurable: true }));
  const endpoint = "https://api.github.com/repos/harmonica80/captureflow/releases/latest";
  await page.route(endpoint, route => route.fulfill({ json: { tag_name: "v0.5.25", assets: [{name: "CaptureFlow-portable.exe"}] } }));
  await page.reload();
  await page.getByRole("button", { name: "檢查", exact: true }).click();
  await expect(page.locator(".footer-version")).toContainText("目前沒有 Mac 正式更新");
  await expect(page.locator(".footer-version.has-update")).toHaveCount(0);
  await page.unroute(endpoint);
  await page.route(endpoint, route => route.fulfill({ json: { tag_name: "v0.5.25", assets: [{name: "CaptureFlow-macos.dmg"}] } }));
  await page.getByRole("button", { name: "檢查", exact: true }).click();
  await expect(page.locator(".footer-version.has-update")).toContainText("v0.5.25");
});

test("stamp tool places numbered, cursor and general stamps", async ({ page }) => {
  await page.getByRole("button", { name: "圖章", exact: true }).click();
  const panel = page.getByRole("dialog", { name: "圖章" });
  await expect(panel).toBeVisible();
  await expect(panel.getByRole("button")).toHaveCount(7 + 3 + 36);
  await panel.getByRole("button", { name: "數字圖章，第 2 色" }).click();
  await expect(panel).toBeHidden();
  const box = (await page.locator(".annotation-stage svg").boundingBox())!;
  await page.mouse.click(box.x + box.width * 0.3, box.y + box.height * 0.3);
  await page.mouse.click(box.x + box.width * 0.5, box.y + box.height * 0.3);
  const numbers = page.locator('[data-object-type="number"]');
  await expect(numbers).toHaveCount(2);
  await expect(numbers.nth(1).locator("text")).toHaveText("2");
  await page.getByRole("spinbutton", { name: "修改序號" }).fill("9");
  await expect(numbers.nth(1).locator("text")).toHaveText("9");
  await expect.poll(() => page.evaluate(() => (window as any).qa.saved.at(-1)?.objects.at(-1))).toMatchObject({
    type: "number", shape: "stamp", color: "#1D5FB4", number: 9,
  });

  await page.getByRole("button", { name: "選擇圖章" }).click();
  await page.getByRole("dialog", { name: "圖章" }).getByRole("button", { name: "打勾" }).click();
  await page.mouse.click(box.x + box.width * 0.6, box.y + box.height * 0.6);
  await page.getByRole("button", { name: "選擇圖章" }).click();
  await page.getByRole("dialog", { name: "圖章" }).getByRole("button", { name: "手指游標" }).click();
  await page.mouse.click(box.x + box.width * 0.7, box.y + box.height * 0.6);
  await expect(page.locator('[data-object-type="stamp"]')).toHaveCount(2);
  await expect.poll(() => page.evaluate(() => (window as any).qa.saved.at(-1)?.objects.slice(-2))).toMatchObject([
    { type: "stamp", kind: "check" },
    { type: "stamp", kind: "cursor-hand" },
  ]);
  await page.getByRole("button", { name: "復原" }).click();
  await expect(page.locator('[data-object-type="stamp"]')).toHaveCount(1);
});

test("magnifier tool magnifies an area with selectable callout styles", async ({ page }) => {
  await page.getByRole("button", { name: "局部放大鏡", exact: true }).click();
  const box = (await page.locator(".annotation-stage svg").boundingBox())!;
  await page.mouse.move(box.x + box.width * 0.2, box.y + box.height * 0.6);
  await page.mouse.down();
  await page.mouse.move(box.x + box.width * 0.3, box.y + box.height * 0.75);
  await page.mouse.up();
  const magnifier = page.locator('[data-object-type="magnifier"]');
  await expect(magnifier).toHaveCount(1);
  await expect(magnifier.locator("image")).toHaveAttribute("href", /^data:image\/png/);
  await expect(magnifier.locator(".magnifier-badge text")).toHaveText("2×");
  const saved = () => page.evaluate(() => (window as any).qa.saved.at(-1)?.objects.at(-1));
  await expect.poll(saved).toMatchObject({ type: "magnifier", style: "cone", scale: 2 });
  const first = await saved();
  // The lens is placed beside the area and inside the picture.
  expect(first.lx - first.sx).toBeGreaterThan(0);
  expect(first.lx + first.sw).toBeLessThanOrEqual(600);

  for (const [name, style] of [["圓形＋箭頭", "arrow"], ["原地放大", "inplace"], ["圓角方框＋連接線", "rectcone"], ["圓形對話框", "bubble"]]) {
    await page.getByRole("button", { name, exact: true }).click();
    await expect.poll(saved).toMatchObject({ type: "magnifier", style });
  }
  await page.getByRole("button", { name: "3×", exact: true }).click();
  await expect.poll(saved).toMatchObject({ scale: 3 });
  await page.getByRole("checkbox", { name: "倍率標籤" }).uncheck();
  await expect(magnifier.locator(".magnifier-badge")).toHaveCount(0);

  // The hover frame hugs the magnifier, not the whole picture held inside the lens.
  await magnifier.hover();
  const frame = (await page.locator(".annotation-hover").boundingBox())!;
  expect(frame.width).toBeLessThan(box.width * 0.9);
  expect(frame.height).toBeLessThan(box.height * 0.9);

  // Dragging the lens moves only the lens; the magnified area stays put.
  const before = await saved();
  const lens = magnifier.locator("image");
  const lensBox = (await lens.boundingBox())!;
  const scaleX = box.width / 600;
  await page.mouse.move(box.x + before.lx * scaleX, box.y + before.ly * scaleX);
  await page.mouse.down();
  await page.mouse.move(box.x + (before.lx - 30) * scaleX, box.y + (before.ly + 20) * scaleX, { steps: 4 });
  await page.mouse.up();
  expect(lensBox.width).toBeGreaterThan(0);
  await expect.poll(async () => (await saved()).lx).toBeCloseTo(before.lx - 30, 0);
  expect((await saved()).sx).toBeCloseTo(before.sx, 5);

  await page.getByRole("button", { name: "套用標註並另存圖片" }).click();
  await expect.poll(() => page.evaluate(() => (window as any).qa.calls.some((c: any) => c.command === "save_composited_image"))).toBe(true);
});

