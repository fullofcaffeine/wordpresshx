import assert from "node:assert/strict";
import fs from "node:fs";
import process from "node:process";

import { chromium } from "playwright";

import { axeReports, axeViolations, expect, failsWhileBroken, tabThrough } from "./accessibility.mjs";

// Uses the editor-sidebar example (examples/editor-sidebar), installed from
// its wphx-built ZIP, in the WordPress 7.0 block editor. Every expected value
// is written by hand from the example's source. Arguments: the site, the
// draft post and page, the sidebar's registered name, the plugin slug, a
// German-speaking administrator's login, password and draft post, the German
// sidebar title that the test's translation file gives, and the evidence file.
// The German panel text below is written by hand from
// scripts/examples/todo-readiness-de_DE.po.
const [baseUrl, postId, pageId, pluginName, slug, translatorLogin, translatorPassword, translatorPostId, germanTitle, evidencePath] =
  process.argv.slice(2);
assert.match(baseUrl, /^http:\/\/[a-z0-9-]+(?::[0-9]+)?$/);
assert.match(postId, /^[1-9][0-9]*$/);
assert.match(pageId, /^[1-9][0-9]*$/);
assert.match(pluginName, /^[a-z][a-z0-9]*(?:-[a-z0-9]+)+$/);
assert.match(slug, /^[a-z0-9]+(?:-[a-z0-9]+)*$/);
assert.match(translatorPostId, /^[1-9][0-9]*$/);
assert.ok(translatorLogin && translatorPassword && germanTitle && evidencePath, "the translator, the German title and the evidence path are required");
const scriptPath = `/wp-content/plugins/${slug}/editor/extensions.js`;
const handle = `wphx-${slug}-editor-extensions`;

const browser = await chromium.launch({ headless: true });
const context = await browser.newContext({ viewport: { width: 1440, height: 1000 } });
let page = await context.newPage();
const consoleErrors = [];
const pageErrors = [];
let scriptRequests = 0;
function watch(target) {
  target.on("console", (message) => {
    if (message.type() === "error") {
      consoleErrors.push(message.text());
    }
  });
  target.on("pageerror", (error) => pageErrors.push(error.message));
  target.on("request", (request) => {
    if (new URL(request.url()).pathname === scriptPath) {
      scriptRequests += 1;
    }
  });
}
watch(page);

async function login(user = "wordpresshx_admin", password = "wordpresshx-test-only") {
  await page.goto(`${baseUrl}/wp-login.php`, { waitUntil: "domcontentloaded" });
  // WordPress moves the focus to the name 200 ms after the page has loaded: before that, the password could go into the name's field.
  await page.locator("#user_login:focus").waitFor();
  await page.locator("#user_login").fill(user);
  await page.locator("#user_pass").fill(password);
  // Wait for the redirect to wp-admin, not for the dashboard's load event, which can take longer
  // than the timeout in a new site; the next step opens another page (wordpresshx-g8.1.8).
  await Promise.all([
    page.waitForURL(/\/wp-admin\//, { waitUntil: "commit" }),
    page.locator("#wp-submit").click(),
  ]);
}

// The editor page loads the plugin's editor script once, from one script
// element. WordPress prints the script's translations before it, once, only
// for a language that has a translation file (here German). A page of a fresh
// browser context requests the script once; a later page may take it from the
// cache.
async function scriptLoadedOnce(fresh, translated) {
  const loaded = await page.evaluate(
    ({ path, id }) => ({
      elements: [...document.querySelectorAll("script[src]")].filter((script) => new URL(script.src).pathname === path).length,
      translations: document.querySelectorAll(`script#${id}-js-translations`).length,
    }),
    { path: scriptPath, id: handle }
  );
  assert.deepEqual(loaded, { elements: 1, translations: translated ? 1 : 0 }, "the editor page does not load the editor extensions script exactly once");
  assert.ok(fresh ? scriptRequests === 1 : scriptRequests <= 1, `the editor page requested the editor extensions script ${scriptRequests} times`);
  return { ...loaded, requests: scriptRequests };
}

async function dismissWelcomeGuide() {
  // A user's first visit opens the editor's welcome guide; the preference closes it and keeps it closed.
  await page.evaluate(() => window.wp.data.dispatch("core/preferences").set("core/edit-post", "welcomeGuide", false));
  const guide = page.locator(".components-guide").first();
  if (await guide.isVisible().catch(() => false)) {
    await guide.getByRole("button", { name: /^Close$/i }).click();
  }
}

async function openOptions() {
  const options = page.getByRole("button", { name: /Options/i }).first();
  try {
    await options.waitFor({ state: "visible" });
  } catch (error) {
    const buttonNames = await page
      .locator("button")
      .evaluateAll((buttons) =>
        buttons.map((button) => ({
          ariaLabel: button.getAttribute("aria-label"),
          className: button.className,
          text: button.textContent?.trim() ?? "",
          title: button.getAttribute("title"),
        }))
      )
      .catch(() => []);
    console.error(
      JSON.stringify(
        {
          buttonNames,
          consoleErrors,
          pageErrors,
          title: await page.title(),
          url: page.url(),
        },
        null,
        2
      )
    );
    throw error;
  }
  await options.focus();
  await options.press("Enter");
  return options;
}

await login();
await page.goto(`${baseUrl}/wp-admin/post.php?post=${postId}&action=edit`, {
  waitUntil: "domcontentloaded",
});
await page.locator(".edit-post-layout, .interface-interface-skeleton").first().waitFor({
  state: "visible",
  timeout: 60_000,
});
await dismissWelcomeGuide();
const scriptLoad = await scriptLoadedOnce(true, false);

const optionsButton = await openOptions();
const menuItem = page.getByRole("menuitemcheckbox", {
  name: "Todo Studio readiness",
});
await menuItem.waitFor({ state: "visible" });
await menuItem.focus();
await menuItem.press("Enter");

const sidebar = page.getByTestId("wphx-readiness-sidebar");
await sidebar.waitFor({ state: "visible" });
assert.equal(
  await page.getByText("TODOSTUDIO / EDITOR CHECK", { exact: true }).count(),
  1
);
let focusEntryTabs = 0;
let focusEnteredSidebar = await sidebar.evaluate((element) =>
  element.contains(document.activeElement)
);
while (!focusEnteredSidebar && focusEntryTabs < 40) {
  await page.keyboard.press("Tab");
  focusEntryTabs += 1;
  focusEnteredSidebar = await sidebar.evaluate((element) =>
    element.contains(document.activeElement)
  );
}
assert.equal(focusEnteredSidebar, true, "focus did not enter the plugin sidebar");

const reviewToggle = page.getByRole("checkbox", {
  name: "Require editorial review",
});
await reviewToggle.focus();
await reviewToggle.press("Space");
assert.equal(await reviewToggle.isChecked(), true);
await reviewToggle.click();
assert.equal(await reviewToggle.isChecked(), false);

const priority = sidebar.locator('[aria-live="polite"]');
await priority.waitFor({ state: "visible" });
assert.equal(await priority.textContent(), "CALM");
await sidebar.getByRole("button", { name: "Change pace" }).click();
await page.waitForFunction(
  (selector) => document.querySelector(selector)?.textContent === "FOCUSED",
  '[data-testid="wphx-readiness-sidebar"] [aria-live="polite"]'
);

// The panel's own part: axe, and every control with the keyboard, from the button before the first one.
const OWN = '[data-testid="wphx-readiness-sidebar"]';
assert.deepEqual(await axeViolations(page, OWN), []);
const controls = async () => {
  await reviewToggle.focus();
  await page.keyboard.press("Shift+Tab");
  await tabThrough(page, ['checkbox "Require editorial review"', 'button "Change pace"']);
};
await controls();
await page.keyboard.press("Enter");
await expect(priority).toHaveText("URGENT");
await expect(sidebar.getByRole("button", { name: "Change pace" })).toBeFocused();
// Each check reports the fault that it is for.
const pace = sidebar.getByRole("button", { name: "Change pace" });
// The pointer and the focus change the colors that WordPress gives the button; both must stay readable on the dark panel.
await pace.hover();
assert.deepEqual(await axeViolations(page, OWN), []);
await page.mouse.move(0, 0);
await pace.focus();
await expect(pace).toHaveCSS("box-shadow", /^rgb\(244, 240, 230\) /);
await axeReports(page, OWN, "label-content-name-mismatch", pace, "aria-label", "Cycle publishing priority");
await failsWhileBroken(pace, "tabindex", "-1", 'not on button "Change pace"', controls);

const sidebarToggle = page.getByRole("button", {
  name: "Todo Studio readiness",
});
await sidebarToggle.focus();
await sidebarToggle.press("Enter");
await sidebar.waitFor({ state: "hidden" });
const focusAfterClose = await page.evaluate(() => ({
  ariaLabel: document.activeElement?.getAttribute("aria-label") ?? "",
  tagName: document.activeElement?.tagName ?? "",
}));
assert.ok(
  focusAfterClose.tagName === "BUTTON" &&
    /Todo Studio readiness/i.test(focusAfterClose.ariaLabel),
  `focus was not restored to an editor control: ${JSON.stringify(focusAfterClose)}`
);

const unregister = await page.evaluate((name) => {
  const before = window.wp.plugins.getPlugin(name) !== undefined;
  const removed = window.wp.plugins.unregisterPlugin(name);
  const after = window.wp.plugins.getPlugin(name) !== undefined;
  return { after, before, removed: removed !== undefined };
}, pluginName);
assert.deepEqual(unregister, { after: false, before: true, removed: true });

scriptRequests = 0;
await page.goto(`${baseUrl}/wp-admin/post.php?post=${pageId}&action=edit`, {
  waitUntil: "domcontentloaded",
});
await page.locator(".edit-post-layout, .interface-interface-skeleton").first().waitFor({
  state: "visible",
  timeout: 60_000,
});
await dismissWelcomeGuide();
await openOptions();
assert.equal(
  await page
    .getByRole("menuitemcheckbox", { name: "Todo Studio readiness" })
    .count(),
  0,
  "post-only extension leaked into the page editor"
);
await page.keyboard.press("Escape");
// The script still loads in the page editor; only the sidebar is post-only.
await scriptLoadedOnce(false, false);

// A German-speaking administrator gets the title through the plugin's
// translations: wp_set_script_translations with the plugin slug as the text
// domain, and a translation file where WordPress looks for a language pack's.
const germanContext = await browser.newContext({ viewport: { width: 1440, height: 1000 } });
page = await germanContext.newPage();
watch(page);
scriptRequests = 0;
await login(translatorLogin, translatorPassword);
await page.goto(`${baseUrl}/wp-admin/post.php?post=${translatorPostId}&action=edit`, {
  waitUntil: "domcontentloaded",
});
await page.locator(".edit-post-layout, .interface-interface-skeleton").first().waitFor({
  state: "visible",
  timeout: 60_000,
});
await dismissWelcomeGuide();
const germanScriptLoad = await scriptLoadedOnce(true, true);
await openOptions();
const germanEntry = page.getByRole("menuitemcheckbox", { name: germanTitle });
await germanEntry.waitFor({ state: "visible" });
// The panel's text comes from Runway's tr calls, through the JSON file that
// `wp i18n make-json` wrote from scripts/examples/todo-readiness-de_DE.po.
// "Change pace" is "Tempo <b>&</b> Takt ändern", which React prints as text.
await germanEntry.click();
const germanSidebar = page.getByTestId("wphx-readiness-sidebar");
await germanSidebar.getByRole("heading", { name: "Bevor das live geht" }).waitFor({ state: "visible" });
await germanSidebar.getByRole("checkbox", { name: "Redaktionelle Prüfung verlangen" }).waitFor({ state: "visible" });
await germanSidebar.getByText("Aktuelles Tempo", { exact: true }).waitFor({ state: "visible" });
assert.deepEqual(
  await germanSidebar
    .getByRole("button", { name: "Tempo <b>&</b> Takt ändern" })
    .evaluate((element) => ({ text: element.textContent, markup: element.querySelector("b") !== null })),
  { text: "Tempo <b>&</b> Takt ändern", markup: false },
  "a translation's <b> reached the sidebar as markup",
);

assert.deepEqual(pageErrors, [], `page errors: ${pageErrors.join("\n")}`);
assert.deepEqual(
  consoleErrors,
  [],
  `console errors: ${consoleErrors.join("\n")}`
);
await browser.close();

fs.writeFileSync(
  evidencePath,
  `${JSON.stringify(
    {
      check: "wordpresshx-editor-sidebar-v1",
      germanPanel: "translated-escaped",
      germanScriptLoad,
      germanTitle: true,
      scriptLoad,
      consoleErrors: 0,
      focusAfterClose,
      focusEntryTabs,
      focusEnteredSidebar,
      keyboardToggle: true,
      mousePriority: true,
      outcome: "passed",
      pagePostTypeHidden: true,
      unregister,
    },
    null,
    2
  )}\n`
);
console.log(fs.readFileSync(evidencePath, "utf8"));
