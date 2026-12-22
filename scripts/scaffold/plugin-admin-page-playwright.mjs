// Use Tools > Task review of test-plugin-admin-page.py in Chromium, as an
// editor: axe-core finds no serious or critical violation of WCAG 2 A and AA
// in the page's own markup (core's menu and toolbar are not the plugin's), and
// the second task gets a new due date and its box ticked with the keyboard
// alone. The page's order is the DOM's: due date, box, Save. After the save the
// page shows the answer and the new values, again without a violation.
// Arguments: the page's URL and the evidence file.
import assert from "node:assert/strict";
import fs from "node:fs";
import process from "node:process";

import { expect as playwrightExpect } from "@playwright/test";
import axe from "axe-core";
import { chromium } from "playwright";

const [pageUrl, evidencePath] = process.argv.slice(2);
assert.equal(axe.version, "4.10.2");
// A loaded machine can take longer than the locator assertions' default 5 seconds.
const expect = playwrightExpect.configure({ timeout: 15_000 });
const browser = await chromium.launch({
  headless: true,
  args: ["--host-resolver-rules=MAP wordpresshx.test wordpress-mysql"],
});

async function violations(page) {
  await page.addScriptTag({ content: axe.source });
  const found = await page.evaluate(async () => {
    const result = await window.axe.run(".wrap", {
      runOnly: { type: "tag", values: ["wcag2a", "wcag2aa", "wcag21a", "wcag21aa"] },
    });
    return result.violations.map(({ id, impact, nodes }) => ({ id, impact, targets: nodes.map(({ target }) => target) }));
  });
  assert.deepEqual(
    found.filter(({ impact }) => impact === "serious" || impact === "critical"),
    []
  );
  return found.map(({ id, impact }) => `${id}:${impact}`);
}

let moderateOrMinor;
try {
  const context = await browser.newContext({ viewport: { width: 1280, height: 900 } });
  const page = await context.newPage();
  const errors = [];
  page.on("pageerror", (error) => errors.push(error.message));
  await page.goto(new URL("/wp-login.php", pageUrl).href, { waitUntil: "domcontentloaded" });
  await page.locator("#user_login").fill("wordpresshx_editor");
  await page.locator("#user_pass").fill("wordpresshx-test-only");
  await Promise.all([page.waitForURL(/\/wp-admin\//, { timeout: 60_000 }), page.locator("#wp-submit").click()]);
  await page.goto(pageUrl, { waitUntil: "load" });
  moderateOrMinor = await violations(page);

  const form = page.getByRole("form", { name: "Paint the fence" });
  // From the first row's Save, the Tab key reaches each control of the second row in order.
  await page.getByRole("form").first().getByRole("button", { name: "Save" }).focus();
  await page.keyboard.press("Tab");
  await expect(form.getByRole("textbox", { name: "Due date" })).toBeFocused();
  await page.keyboard.press("ControlOrMeta+a");
  await page.keyboard.type("2027-02-03");
  await page.keyboard.press("Tab");
  await expect(form.getByRole("checkbox", { name: "Notify" })).toBeFocused();
  await page.keyboard.press("Space");
  await page.keyboard.press("Tab");
  await expect(form.getByRole("button", { name: "Save" })).toBeFocused();
  await page.keyboard.press("Enter");

  await expect(page.locator(".wrap .notice-success")).toContainText("Paint the fence is due 2027-02-03.");
  assert.equal(page.url(), pageUrl);
  await expect(form.getByRole("textbox", { name: "Due date" })).toHaveValue("2027-02-03");
  await expect(form.getByRole("checkbox", { name: "Notify" })).toBeChecked();
  await violations(page);
  assert.deepEqual(errors, []);
} finally {
  await browser.close();
}

fs.writeFileSync(evidencePath, JSON.stringify({ axe: axe.version, keyboard: "passed", moderateOrMinor }) + "\n");
