// Open a page with the weekly offers block (examples/existing-plugin) in the block editor. The block is written in
// Haxe, and its style "Chalkboard" is registered by the plugin's own JavaScript, assets/editor.js. Choose the style,
// save, and give the class that the page then has.
import assert from "node:assert/strict";
import fs from "node:fs";
import process from "node:process";

import { chromium } from "playwright";

const [baseUrl, pageId, evidencePath] = process.argv.slice(2);
assert.match(baseUrl, /^http:\/\/[a-z0-9-]+(?::[0-9]+)?$/);
assert.match(pageId, /^[1-9][0-9]*$/);
assert.ok(evidencePath, "evidence path is required");

const browser = await chromium.launch({ headless: true });
const page = await browser.newPage({ viewport: { width: 1280, height: 900 } });
const errors = [];
page.on("console", (entry) => {
  if (entry.type() === "error") errors.push(entry.text());
});
page.on("pageerror", (error) => errors.push(error.message));

await page.goto(`${baseUrl}/wp-login.php`, { waitUntil: "domcontentloaded" });
// WordPress moves the focus to the name 200 ms after the page has loaded: before that, the password could go into the name's field.
await page.locator("#user_login:focus").waitFor();
await page.locator("#user_login").fill("wordpresshx_admin");
await page.locator("#user_pass").fill("wordpresshx-test-only");
await Promise.all([page.waitForURL(/\/wp-admin\//, { waitUntil: "commit", timeout: 120_000 }), page.locator("#wp-submit").click()]);

await page.goto(`${baseUrl}/wp-admin/post.php?post=${pageId}&action=edit`, { waitUntil: "domcontentloaded" });
const canvas = page.frameLocator('iframe[name="editor-canvas"]');
const block = canvas.locator('[data-type="corner-shop/offer-list"]');
await block.getByText("Weekly offers: 3", { exact: true }).waitFor({ state: "visible", timeout: 120_000 });
await block.getByText("Weekly offers: 3", { exact: true }).click();

const style = page.getByRole("button", { name: "Chalkboard", exact: true });
if (!(await style.isVisible())) {
  const settings = page.getByRole("button", { name: "Settings", exact: true });
  if ((await settings.getAttribute("aria-expanded")) !== "true") await settings.click();
}
await style.click();
await canvas.locator('[data-type="corner-shop/offer-list"].is-style-corner-shop-chalk').waitFor({ state: "visible" });
await page.getByRole("button", { name: "Save", exact: true }).click();
await page.getByText("Page updated.", { exact: true }).first().waitFor({ state: "visible", timeout: 60_000 });

assert.deepEqual(errors, [], "the editor logged errors");
await browser.close();
fs.writeFileSync(evidencePath, `${JSON.stringify({ check: "wordpresshx-existing-plugin-editor-v1", style: "chosen-and-saved", outcome: "passed" })}\n`);
