import { test, expect } from "@playwright/test";
import { isNewerVersion, hasMacApplication } from "../src/versionUpdates";

test("semantic version comparisons handle Mac prereleases and stable releases", () => {
  expect(isNewerVersion("0.5.23", "0.5.24-mac.2")).toBe(false);
  expect(isNewerVersion("0.5.24-mac.10", "0.5.24-mac.2")).toBe(true);
  expect(isNewerVersion("0.5.24", "0.5.24-mac.2")).toBe(true);
  expect(isNewerVersion("0.5.24-mac.2", "0.5.24")).toBe(false);
  expect(isNewerVersion("0.5.24+build2", "0.5.24+build1")).toBe(false);
  expect(isNewerVersion("invalid", "0.5.24-mac.2")).toBe(false);
  expect(hasMacApplication([{name:"CaptureFlow-portable.exe"},{name:"SHA256SUMS.txt"}])).toBe(false);
  expect(hasMacApplication([{name:"CaptureFlow-0.5.24-mac.2-AppleSilicon.zip"}])).toBe(true);
  expect(hasMacApplication([{name:"CaptureFlow-0.5.24-macOS-Intel.zip"}])).toBe(true);
});
