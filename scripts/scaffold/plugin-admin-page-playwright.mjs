// Use Tools > Task review of test-plugin-admin-page.py in Chromium, as an
// editor who has no mouse:
//
// - from the page's start, WordPress's skip link and the Tab key reach every
//   control of the page's body, in the order in which it is read, each with its
//   role and name and with a visible focus;
// - a changed date and a ticked box are saved with Enter; the page that comes
//   back says so in an element with the role status, and an answer of the type
//   Error comes with the role alert, the roles that make a screen reader
//   announce a message;
// - after the notice is dismissed, Tab goes on in the page's body and does not
//   start again at the top of the page;
// - axe-core finds nothing in the page's own markup in each of these states.
//
// Then it breaks the open page, one attribute at a time, and requires that
// these checks report it. The argument is the page's URL.
import assert from "node:assert/strict";
import process from "node:process";

import { chromium } from "playwright";

import { axeReports, axeViolations, expect, failsWhileBroken, skipToContent, tabThrough } from "./accessibility.mjs";

const [pageUrl] = process.argv.slice(2);
const OWN = ".wrap";
const row = (title) => ['textbox "Due date"', 'checkbox "Notify"', 'button "Save"', `button "Clear the date of ${title}"`];
const FIRST = row('A <script>alert(1)</script> & \\"roof\\"');
const SECOND = row("Paint the fence");

const browser = await chromium.launch({
  headless: true,
  args: ["--host-resolver-rules=MAP wordpresshx.test wordpress-mysql"],
});
try {
  const page = await browser.newPage({ viewport: { width: 1280, height: 900 } });
  const errors = [];
  page.on("pageerror", (error) => errors.push(error.message));
  await page.goto(new URL("/wp-login.php", pageUrl).href, { waitUntil: "domcontentloaded" });
  await page.locator("#user_login").fill("wordpresshx_editor");
  await page.locator("#user_pass").fill("wordpresshx-test-only");
  await Promise.all([page.waitForURL(/\/wp-admin\//, { timeout: 60_000 }), page.locator("#wp-submit").click()]);
  const form = page.getByRole("form", { name: "Paint the fence" });
  const due = form.locator('[name="due"]');
  const notify = form.locator('[name="notify"]');
  const save = form.locator("button");

  await page.goto(pageUrl, { waitUntil: "load" });
  assert.deepEqual(await axeViolations(page, OWN), []);
  await expect(page.getByRole("status")).toHaveCount(0);
  await skipToContent(page, OWN);
  // The first row and the second, "Paint the fence".
  await tabThrough(page, [...FIRST, ...SECOND]);
  // Back to the second row's date, then forward to its button.
  await tabThrough(page, ['button "Save"', 'checkbox "Notify"', 'textbox "Due date"'], { key: "Shift+Tab" });
  await expect(due).toBeFocused();
  await page.keyboard.press("ControlOrMeta+a");
  await page.keyboard.type("2027-02-03");
  await tabThrough(page, ['checkbox "Notify"']);
  await page.keyboard.press("Space");
  await tabThrough(page, ['button "Save"']);
  await page.keyboard.press("Enter");

  await expect(page.getByRole("status")).toContainText("Paint the fence is due 2027-02-03.");
  await expect(page.getByRole("alert")).toHaveCount(0);
  assert.equal(page.url(), pageUrl);
  await expect(due).toHaveValue("2027-02-03");
  await expect(notify).toBeChecked();
  assert.deepEqual(await axeViolations(page, OWN), []);
  await skipToContent(page, OWN);
  await tabThrough(page, ['button "Dismiss this notice."']);
  await page.keyboard.press("Enter");
  await expect(page.getByRole("status")).toHaveCount(0);
  await tabThrough(page, [...FIRST, 'textbox "Due date"']);

  // The action refuses an empty date. Enter in the field sends the form too.
  await expect(due).toBeFocused();
  await page.keyboard.press("ControlOrMeta+a");
  await page.keyboard.press("Delete");
  await page.keyboard.press("Enter");
  await expect(page.getByRole("alert")).toContainText("Give Paint the fence a due date.");
  await expect(page.getByRole("status")).toHaveCount(0);
  assert.deepEqual(await axeViolations(page, OWN), []);

  await axeReports(page, OWN, "label", due, "aria-label", null);
  await axeReports(page, OWN, "color-contrast", page.locator(".wrap caption"), "style", "color: #aaa; background: #fff");
  // A field that is small and close to the box beside it.
  await axeReports(page, OWN, "target-size", due, "style", "min-height: 0; width: 10px; height: 10px; padding: 0");
  const secondRow = async () => {
    await page.getByRole("button", { name: "Clear the date of A" }).focus();
    await tabThrough(page, SECOND);
  };
  await secondRow();
  await failsWhileBroken(due, "aria-label", "Date", 'the focus is on textbox "Date"', secondRow);
  await failsWhileBroken(notify, "tabindex", "-1", 'the focus is on button "Save", not on checkbox "Notify"', secondRow);
  await failsWhileBroken(notify, "role", "switch", 'the focus is on switch "Notify"', secondRow);
  const plain = "outline: 0 !important; box-shadow: none !important; border-color: #000 !important; background: #fff !important";
  await failsWhileBroken(save, "style", plain, 'nobody can see that button "Save" has the focus', secondRow);
  await failsWhileBroken(save, "style", "opacity: 0", 'nobody can see that button "Save" has the focus', secondRow);
  await failsWhileBroken(save, "style", "clip-path: inset(50%)", 'nobody can see that button "Save" has the focus', secondRow);
  assert.deepEqual(errors, []);

  // The ring that the first control loses, also when its label shows it, is not the focus of the second.
  await page.setContent(`<button>One</button><button style="${plain}">Two</button>`);
  await tabThrough(page, ['button "One"']);
  await assert.rejects(tabThrough(page, ['button "Two"']), /nobody can see that button "Two" has the focus/);
  const ring = "<style>input:focus + label { outline: 2px solid blue }</style>";
  await page.setContent(`${ring}<input type="checkbox" id="one"><label for="one">One</label><button style="${plain}">Two</button>`);
  await tabThrough(page, ['checkbox "One"']);
  await assert.rejects(tabThrough(page, ['button "Two"']), /nobody can see that button "Two" has the focus/);
} finally {
  await browser.close();
}
