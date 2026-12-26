// Use Settings > Greeting settings of test-plugin-settings.py in Chromium, as
// an administrator who has no mouse: the plugin's notices, the page's intro and
// its form are reached with the Tab key in the order in which they are read,
// each control with its role and name and with a visible focus; a new text and
// a changed box are saved with Enter and read back; and axe-core finds nothing
// in the page's own part, before and after the save.
//
// "Settings saved." is WordPress's own notice, from settings_errors(). It has
// no role on any settings page, so a screen reader may not announce it; this
// checks only that it is the first thing after the plugin's notices. The
// argument is the page's URL.
import assert from "node:assert/strict";
import process from "node:process";

import { chromium } from "playwright";

import { axeReports, axeViolations, expect, failsWhileBroken, skipToContent, tabThrough } from "./accessibility.mjs";

const [pageUrl] = process.argv.slice(2);
const OWN = ".wrap";
const NOTICES = ['link "Change the greeting"', 'button "Dismiss this notice."'];
const LINK = 'link "Sign the greeting"';
const FORM = ['textbox "Greeting text"', 'checkbox "Shout the greeting"', 'button "Save Changes"'];

const browser = await chromium.launch({
  headless: true,
  args: ["--host-resolver-rules=MAP wordpresshx.test wordpress-mysql"],
});
try {
  const page = await browser.newPage({ viewport: { width: 1280, height: 900 } });
  const errors = [];
  page.on("pageerror", (error) => errors.push(error.message));
  await page.goto(new URL("/wp-login.php", pageUrl).href, { waitUntil: "domcontentloaded" });
  // WordPress moves the focus to the name 200 ms after the page has loaded: before that, the password could go into the name's field.
  await page.locator("#user_login:focus").waitFor();
  await page.locator("#user_login").fill("wordpresshx_admin");
  await page.locator("#user_pass").fill("wordpresshx-test-only");
  await Promise.all([page.waitForURL(/\/wp-admin\//, { waitUntil: "commit", timeout: 60_000 }), page.locator("#wp-submit").click()]);
  const text = page.locator("#greeting_settings_text");
  const shout = page.locator("#greeting_settings_shout");

  await page.goto(pageUrl, { waitUntil: "load" });
  assert.deepEqual(await axeViolations(page, OWN), []);
  await skipToContent(page, OWN);
  await tabThrough(page, [...NOTICES, LINK, FORM[0]]);
  await page.keyboard.press("ControlOrMeta+a");
  await page.keyboard.type("Good morning");
  await tabThrough(page, [FORM[1], FORM[2]]);
  await Promise.all([page.waitForURL(/&settings-updated=true$/), page.keyboard.press("Enter")]);

  await expect(page.locator("#setting-error-settings_updated")).toContainText("Settings saved.");
  await expect(text).toHaveValue("Good morning");
  assert.deepEqual(await axeViolations(page, OWN), []);
  await skipToContent(page, OWN);
  await tabThrough(page, [...NOTICES, 'button "Dismiss this notice."', LINK, FORM[0], FORM[1]]);
  // An unticked box saves "not shouted", so the notice that says it is shouted goes.
  await page.keyboard.press("Space");
  await tabThrough(page, [FORM[2]]);
  await Promise.all([page.waitForEvent("load"), page.keyboard.press("Enter")]);
  await expect(shout).not.toBeChecked();
  await expect(page.getByRole("link", { name: "Change the greeting" })).toHaveCount(0);
  assert.deepEqual(await axeViolations(page, OWN), []);

  await axeReports(page, OWN, "label", page.locator('label[for="greeting_settings_text"]'), "for", "another_field");
  const fields = async () => {
    await page.getByRole("link", { name: "Sign the greeting" }).focus();
    await tabThrough(page, FORM);
  };
  await fields();
  await failsWhileBroken(shout, "tabindex", "-1", 'the focus is on button "Save Changes", not on checkbox', fields);
  assert.deepEqual(errors, []);
} finally {
  await browser.close();
}
