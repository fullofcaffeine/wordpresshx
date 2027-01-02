// Use the meta panels of the task-panel plugin (packages/cli/test/plugin-meta-panel)
// in the WordPress 7.0 block editor, with SCRIPT_DEBUG on, as an administrator
// and as an editor without manage_options. Every expected value is written by
// hand from the plugin's declaration: the panel "Task details" has the
// fields Due date (String, default ""), Done (Bool, false) and Estimate (Int, 1,
// needs manage_options); the panel "Review" has Score and Votes (each Int, 0,
// needs manage_options); the panel "Chore details" has Room (String, "", the plugin's
// own control: a text field and a Kitchen button), Effort (Int, 1, needs
// manage_options, the plugin's own control: one hour less, the hours, one hour
// more), Urgent (Bool, false, the panel's toggle), Archived (Bool, false,
// hidden), Day (a closed set, "any", the panel's list) and Backup day (the same
// set, "any", the plugin's own control: a button for the next day).
// The plugin's two blocks, Day note (static, "any") and Day badge (dynamic,
// "workday"), have an attribute of the same set, and a list of it in the block.
// Arguments: the site, the evidence file, the adopted task, the
// archived chore whose effort is 2147483647 and whose day row holds "sunday", no
// word of the set, and the post whose blocks hold "sunday" too.
import assert from "node:assert/strict";
import fs from "node:fs";
import process from "node:process";

import { chromium } from "playwright";

import { axeReports, axeViolations, expect, failsWhileBroken, tabThrough } from "./accessibility.mjs";

const [baseUrl, evidencePath, adoptedArgument, largestArgument, storedDaysArgument] = process.argv.slice(2);
// A draft task of the administrator whose estimate row holds 3000000000 (plugin-meta-panel-wordpress.php adopt).
const adopted = Number(adoptedArgument);
// A draft chore of the administrator whose effort is 2147483647 and which is archived (plugin-meta-panel-wordpress.php chore).
const largest = Number(largestArgument);
// A published post whose day blocks hold words that are not in the set (plugin-meta-panel-wordpress.php day-blocks).
const storedDays = Number(storedDaysArgument);
assert.match(baseUrl, /^http:\/\/[a-z0-9-]+(?::[0-9]+)?$/);
assert.ok(evidencePath, "the evidence path is required");

const TASK = "task_panel_task";
const REVIEW = "task_panel_review";
const CHORE = "task_panel_chore";
const TASK_PANEL = "task-panel-task-meta";
const REVIEW_PANEL = "task-panel-review-meta";
const HELP = "Enter a whole number from -2147483648 to 2147483647.";
const FALLBACK = "WordPress could not read the saved value. This field shows its default.";
const PASSWORD = "wordpresshx-test-only";

const browser = await chromium.launch({ headless: true });
const consoleMessages = [];
const pageErrors = [];
const saves = [];

async function session(login) {
  const context = await browser.newContext({ viewport: { width: 1440, height: 1000 } });
  const page = await context.newPage();
  page.on("console", (entry) => {
    if (entry.type() === "error" || entry.type() === "warning") {
      consoleMessages.push({ user: login, type: entry.type(), text: entry.text(), url: entry.location().url });
    }
  });
  page.on("pageerror", (error) => pageErrors.push(`${login}: ${error.message}`));
  // Each save of a post: the meta keys it sends and what the REST API answers.
  page.on("response", async (response) => {
    const request = response.request();
    // The post itself, not its autosaves.
    const match = /\/wp\/v2\/(task_panel_[a-z]+)\/([0-9]+)(?=$|[?&])/.exec(decodeURIComponent(request.url()));
    if (request.method() !== "POST" || match === null) {
      return;
    }
    const body = request.postDataJSON() ?? {};
    saves.push({
      user: login,
      postType: match[1],
      post: Number(match[2]),
      status: response.status(),
      metaKeys: body.meta === undefined ? null : Object.keys(body.meta).sort(),
    });
  });
  await page.goto(`${baseUrl}/wp-login.php`, { waitUntil: "domcontentloaded" });
  // WordPress moves the focus to the name 200 ms after the page has loaded: before that, the password could go into the name's field.
  await page.locator("#user_login:focus").waitFor();
  await page.locator("#user_login").fill(login);
  await page.locator("#user_pass").fill(PASSWORD);
  await Promise.all([page.waitForURL(/\/wp-admin\//, { waitUntil: "commit", timeout: 120_000 }), page.locator("#wp-submit").click()]);
  return page;
}

async function openEditor(page, path, tab) {
  await page.goto(`${baseUrl}${path}`, { waitUntil: "domcontentloaded" });
  await page.locator(".edit-post-layout, .interface-interface-skeleton").first().waitFor({ state: "visible", timeout: 120_000 });
  await page.waitForFunction(() => window.wp?.data?.select("core/editor")?.getCurrentPostId() !== null, undefined, { timeout: 60_000 });
  // For a post that another user had open within WordPress's lock time (150 seconds), the editor first shows a
  // modal, which hides the rest of the page: the lock, which a second user takes over.
  const settingsButton = page.getByRole("button", { name: "Settings", exact: true });
  const takeOver = page.getByRole("link", { name: "Take over", exact: true });
  for (let attempt = 0; attempt < 4; attempt += 1) {
    try {
      await settingsButton.or(takeOver).first().waitFor({ state: "visible", timeout: 60_000 });
    } catch (error) {
      const dialogs = await page.locator('[role="dialog"]').allTextContents().catch(() => []);
      const buttons = await page.getByRole("button").allTextContents().catch(() => []);
      console.error(JSON.stringify({ url: page.url(), dialogs, buttons: buttons.slice(0, 40), pageErrors }, null, 2));
      throw error;
    }
    if (await takeOver.isVisible()) {
      await takeOver.click();
      await page.locator(".edit-post-layout, .interface-interface-skeleton").first().waitFor({ state: "visible", timeout: 120_000 });
      continue;
    }
    break;
  }
  // SCRIPT_DEBUG is on: the editor runs React's development build, which reports React's warnings.
  const react = await page.evaluate(() =>
    [...document.scripts].map((script) => script.src && new URL(script.src).pathname).filter((path) => /\/vendor\/react(\.min)?\.js$/.test(path)),
  );
  assert.deepEqual(react, ["/wp-includes/js/dist/vendor/react.js"], "the editor does not run React's development build");
  // The document settings sidebar, on the post type's own tab.
  const settings = page.getByRole("button", { name: "Settings", exact: true }).first();
  if ((await settings.getAttribute("aria-expanded")) !== "true") {
    await settings.click();
  }
  // The tab of the post (named after the post type), not the block's.
  const documentTab = page.getByRole("tab", { name: tab, exact: true });
  if (await documentTab.isVisible().catch(() => false)) {
    await documentTab.click();
  }
  return page.evaluate(() => ({
    id: window.wp.data.select("core/editor").getCurrentPostId(),
    type: window.wp.data.select("core/editor").getCurrentPostType(),
  }));
}

/** The panels that the user's preferences hold open. */
function openPanels(page) {
  return page.evaluate(() => window.wp.data.select("core/preferences").get("core", "openPanels") ?? []);
}

/** The panel's header button, whose aria-expanded says whether the panel is open. */
function panelButton(page, title) {
  return page.locator(".components-panel__body-toggle", { hasText: new RegExp(`^${title}$`) });
}

async function openPanel(page, title) {
  const button = panelButton(page, title);
  await expect(button).toBeVisible();
  if ((await button.getAttribute("aria-expanded")) !== "true") {
    await button.click();
  }
  await expect(button).toHaveAttribute("aria-expanded", "true");
}

function meta(page) {
  return page.evaluate(() => {
    const value = window.wp.data.select("core/editor").getEditedPostAttribute("meta") ?? {};
    return Object.fromEntries(Object.entries(value).filter(([key]) => key.startsWith("_task_panel_")));
  });
}

/** The chore's edited meta, by field. */
function choreMeta(page) {
  return page.evaluate(() => {
    const value = window.wp.data.select("core/editor").getEditedPostAttribute("meta") ?? {};
    return {
      room: value._task_panel_room,
      effort: value._task_panel_effort,
      urgent: value._task_panel_urgent,
      archived: value._task_panel_archived,
      // Null for a stored word that the set does not have; an edit of another field leaves the key out.
      day: value._task_panel_day ?? null,
      backup: value._task_panel_backup,
    };
  });
}

function choreFields(page) {
  const effort = page.getByRole("group", { name: "Effort", exact: true });
  return {
    room: page.getByRole("textbox", { name: "Room", exact: true }),
    kitchen: page.getByRole("button", { name: "Kitchen", exact: true }),
    // The room control's own state: a note after its Kitchen button was pressed.
    note: page.locator(".task-panel-room__note"),
    effort,
    less: effort.getByRole("button", { name: "One hour less", exact: true }),
    more: effort.getByRole("button", { name: "One hour more", exact: true }),
    hours: effort.locator(".task-panel-effort__hours"),
    urgent: page.getByRole("checkbox", { name: "Urgent", exact: true }),
    archived: page.getByRole("checkbox", { name: "Archived", exact: true }),
    day: page.getByRole("combobox", { name: "Day", exact: true }),
    backup: page.getByRole("group", { name: "Backup day", exact: true }).locator(".task-panel-backup__day"),
    nextBackup: page.getByRole("button", { name: "Next backup day", exact: true }),
  };
}

/** The chore's edited meta is `want` (`archived` false and both days "any" unless it says otherwise), and its controls show it. */
async function choreShows(page, shown) {
  const want = { archived: false, day: "any", backup: "any", ...shown };
  await page
    .waitForFunction(
      (expected) => {
        const value = window.wp.data.select("core/editor").getEditedPostAttribute("meta") ?? {};
        return (
          value._task_panel_room === expected.room &&
          value._task_panel_effort === expected.effort &&
          value._task_panel_urgent === expected.urgent &&
          (value._task_panel_day ?? null) === expected.day &&
          value._task_panel_backup === expected.backup
        );
      },
      want,
      { timeout: 15_000 },
    )
    .catch(() => undefined);
  assert.deepEqual(await choreMeta(page), want);
  const controls = choreFields(page);
  await expect(controls.room).toHaveValue(want.room);
  await expect(controls.hours).toHaveText(String(want.effort));
  await expect(controls.urgent).toBeChecked({ checked: want.urgent });
  // A stored word that the set does not have reads as null through the REST API, and its list shows the default.
  await expect(controls.day).toHaveValue(want.day ?? "any");
  await expect(controls.day).toHaveAccessibleDescription(want.day === null ? FALLBACK : "");
  await expect(controls.backup).toHaveText({ any: "None", workday: "Monday", weekend: "Saturday" }[want.backup]);
}

function history(page) {
  return page.evaluate(() => ({
    undo: window.wp.data.select("core/editor").hasEditorUndo(),
    redo: window.wp.data.select("core/editor").hasEditorRedo(),
  }));
}

function fields(page) {
  return {
    due: page.getByRole("textbox", { name: "Due date", exact: true }),
    done: page.getByRole("checkbox", { name: "Done", exact: true }),
    estimate: page.getByRole("spinbutton", { name: "Estimate", exact: true }),
  };
}

/** The edited meta is `want`, and the panel's controls show it. */
async function taskShows(page, want) {
  await page
    .waitForFunction(
      (expected) => {
        const value = window.wp.data.select("core/editor").getEditedPostAttribute("meta") ?? {};
        return value._task_panel_due === expected.due && value._task_panel_done === expected.done && value._task_panel_estimate === expected.estimate;
      },
      want,
      { timeout: 15_000 },
    )
    .catch(() => undefined);
  assert.deepEqual(await meta(page), { _task_panel_due: want.due, _task_panel_done: want.done, _task_panel_estimate: want.estimate });
  const controls = fields(page);
  await expect(controls.due).toHaveValue(want.due);
  await expect(controls.done).toBeChecked({ checked: want.done });
  await expect(controls.estimate).toHaveValue(String(want.estimate));
}

async function save(page) {
  await page.evaluate(() => window.wp.data.dispatch("core/editor").savePost());
  await page.waitForFunction(
    () => !window.wp.data.select("core/editor").isSavingPost() && !window.wp.data.select("core/editor").isEditedPostDirty(),
    undefined,
    { timeout: 60_000 },
  );
}

/** Marks the panel, so that the accessibility checks read it and not WordPress's editor, and gives its selector. */
async function own(page, title) {
  await panelButton(page, title).evaluate((button) => button.closest(".components-panel__body").setAttribute("data-own-panel", ""));
  return "[data-own-panel]";
}

/**
 * What axe leaves undecided about the Day list, after a check of the same thing here. SelectControl draws its border on
 * a transparent element that lies over the whole <select> (.components-input-control__backdrop), so axe does not decide
 * which background the text has. It must be the nearest ancestor's with a color, and WCAG 1.4.3 asks for 4.5 to 1.
 */
async function undecidedDay(page) {
  const { id, color, background, over } = await choreFields(page).day.evaluate((select) => {
    const clear = (element) => getComputedStyle(element).backgroundColor === "rgba(0, 0, 0, 0)" && getComputedStyle(element).backgroundImage === "none";
    let behind = select;
    while (clear(behind)) behind = behind.parentElement;
    const box = select.getBoundingClientRect();
    const over = [...select.parentElement.querySelectorAll("*")].filter((element) => {
      const other = element.getBoundingClientRect();
      const apart = other.right <= box.left || other.left >= box.right || other.bottom <= box.top || other.top >= box.bottom;
      return element !== select && !select.contains(element) && !apart && !clear(element);
    });
    return {
      id: select.id,
      color: getComputedStyle(select).color,
      background: getComputedStyle(behind).backgroundColor,
      over: over.map((element) => element.outerHTML),
    };
  });
  assert.deepEqual(over, [], "an element with a background lies over the Day list");
  const luminance = (value) => {
    const channels = /^rgb\((\d+), (\d+), (\d+)\)$/.exec(value);
    assert.ok(channels !== null, `not an opaque color: ${value}`);
    const [red, green, blue] = channels.slice(1).map((channel) => {
      const part = Number(channel) / 255;
      return part <= 0.04045 ? part / 12.92 : ((part + 0.055) / 1.055) ** 2.4;
    });
    return 0.2126 * red + 0.7152 * green + 0.0722 * blue;
  };
  const [light, dark] = [luminance(color), luminance(background)].sort((one, other) => other - one);
  const ratio = (light + 0.05) / (dark + 0.05);
  assert.ok(ratio >= 4.5, `the Day list has the contrast ${ratio.toFixed(2)}: ${color} on ${background}`);
  return `color-contrast (undecided): #${id}`;
}

/** From the panel's header button through `stops` with the Tab key. */
async function walk(page, title, stops) {
  await panelButton(page, title).focus();
  await tabThrough(page, stops);
}

// --- An administrator, who may write every field.
const admin = await session("wordpresshx_admin");
const task = await openEditor(admin, `/wp-admin/post-new.php?post_type=${TASK}`, "Task");
assert.equal(task.type, TASK);
assert.ok(Number.isInteger(task.id) && task.id > 0, `no post ID: ${JSON.stringify(task)}`);
// A clean preference: the panel starts closed.
const adminPanelsAtStart = await openPanels(admin);
assert.ok(!adminPanelsAtStart.includes(`${TASK_PANEL}/meta`), `the administrator's panel starts open: ${adminPanelsAtStart}`);
await expect(panelButton(admin, "Task details")).toHaveAttribute("aria-expanded", "false");
await openPanel(admin, "Task details");
assert.ok((await openPanels(admin)).includes(`${TASK_PANEL}/meta`), "opening the panel did not record it in the preferences");
// The review panel shows only in a review's editor.
await expect(panelButton(admin, "Review")).toHaveCount(0);
const controls = fields(admin);
// A new task stores no meta: each control shows the field's default.
await taskShows(admin, { due: "", done: false, estimate: 1 });
await expect(admin.getByText(FALLBACK, { exact: true })).toHaveCount(0);
await admin.evaluate(() => window.wp.data.dispatch("core/editor").editPost({ title: "Write the report" }));
const beforeFields = await history(admin);
assert.deepEqual(beforeFields, { undo: true, redo: false });

// One edit per field, each one undo level.
await controls.due.fill("2026-12-31");
await taskShows(admin, { due: "2026-12-31", done: false, estimate: 1 });
await controls.done.check();
await taskShows(admin, { due: "2026-12-31", done: true, estimate: 1 });
await controls.estimate.fill("5");
await taskShows(admin, { due: "2026-12-31", done: true, estimate: 5 });

// Text that is no whole number in range writes nothing: it stays as typed, marked invalid with the help text.
const invalidInt = {};
for (const text of ["3000000000", "-2147483649", "2.5", ""]) {
  await controls.estimate.fill(text);
  await expect(controls.estimate).toHaveAttribute("aria-invalid", "true");
  await expect(admin.getByText(HELP, { exact: true })).toBeVisible();
  invalidInt[text] = (await meta(admin))._task_panel_estimate;
}
assert.deepEqual(invalidInt, { 3000000000: 5, "-2147483649": 5, 2.5: 5, "": 5 }, "a number field wrote a value that is no whole number in range");
await controls.estimate.fill("5");
await expect(controls.estimate).toHaveAttribute("aria-invalid", "false");
await expect(admin.getByText(HELP, { exact: true })).toHaveCount(0);
await taskShows(admin, { due: "2026-12-31", done: true, estimate: 5 });

// The editor's Undo button steps back one field at a time, newest first, and its Redo button forward again.
const undo = admin.getByRole("button", { name: "Undo", exact: true });
const redo = admin.getByRole("button", { name: "Redo", exact: true });
await undo.click();
await taskShows(admin, { due: "2026-12-31", done: true, estimate: 1 });
await undo.click();
await taskShows(admin, { due: "2026-12-31", done: false, estimate: 1 });
await undo.click();
await taskShows(admin, { due: "", done: false, estimate: 1 });
assert.deepEqual(await history(admin), { undo: true, redo: true }, "the three edits made other than three undo levels");
assert.equal(await admin.evaluate(() => window.wp.data.select("core/editor").getEditedPostAttribute("title")), "Write the report");
await redo.click();
await taskShows(admin, { due: "2026-12-31", done: false, estimate: 1 });
await redo.click();
await taskShows(admin, { due: "2026-12-31", done: true, estimate: 1 });
await redo.click();
await taskShows(admin, { due: "2026-12-31", done: true, estimate: 5 });
assert.deepEqual(await history(admin), { undo: true, redo: false });

await save(admin);
// The reloaded editor shows the stored values, in the panel that the preference keeps open.
await openEditor(admin, `/wp-admin/post.php?post=${task.id}&action=edit`, "Task");
await expect(panelButton(admin, "Task details")).toHaveAttribute("aria-expanded", "true");
await taskShows(admin, { due: "2026-12-31", done: true, estimate: 5 });
assert.deepEqual(await history(admin), { undo: false, redo: false });
const taskPanel = await own(admin, "Task details");
assert.deepEqual(await axeViolations(admin, taskPanel), []);
const taskWalk = () => walk(admin, "Task details", ['textbox "Due date"', 'checkbox "Done"', 'spinbutton "Estimate"']);
await taskWalk();
// Each check reports the fault that it is for.
await axeReports(admin, taskPanel, "label", admin.locator("[data-own-panel] label", { hasText: "Due date" }), "for", "another-field");
await failsWhileBroken(controls.done, "tabindex", "-1", 'not on checkbox "Done"', taskWalk);

// Text typed over a value gives way when the value changes otherwise: after Undo, the field shows the restored value.
await controls.estimate.fill("6");
await taskShows(admin, { due: "2026-12-31", done: true, estimate: 6 });
await controls.estimate.fill("");
await expect(controls.estimate).toHaveAttribute("aria-invalid", "true");
await undo.click();
await taskShows(admin, { due: "2026-12-31", done: true, estimate: 5 });
await expect(controls.estimate).toHaveAttribute("aria-invalid", "false");
// core-data applies an undo as an edit, so the post counts as changed: save it, with the values it stores.
await save(admin);

// The panel shows only what the plugin's own settings key says about this post. Settings about another post,
// or with values of another type, hide every field; a value of the list that is not a key hides only itself.
const answer = await admin.evaluate(() => window.wp.data.select("core/editor").getEditorSettings().wphx_task_panel_post_meta);
assert.deepEqual(answer, { postId: task.id, writable: ["_task_panel_due", "_task_panel_done", "_task_panel_estimate"] });
async function answerWith(value) {
  await admin.evaluate((next) => window.wp.data.dispatch("core/editor").updateEditorSettings({ wphx_task_panel_post_meta: next }), value);
}
const hiddenBy = [];
for (const [name, value] of [
  ["anotherPost", { postId: task.id + 1000, writable: answer.writable }],
  ["postIdAsText", { postId: String(task.id), writable: answer.writable }],
  ["writableAsObject", { postId: task.id, writable: { _task_panel_due: true } }],
  ["none", null],
]) {
  // Each case starts from the shown panel, so its absence is this value's doing.
  await answerWith(answer);
  await expect(controls.estimate).toBeVisible();
  await answerWith(value);
  await expect(panelButton(admin, "Task details")).toHaveCount(0);
  hiddenBy.push(name);
}
// PHP sends both fields on the answer itself. Make the prototype in the browser so it survives the dispatch.
await answerWith(answer);
await expect(controls.estimate).toBeVisible();
await admin.evaluate(({ postId, writable }) => {
  const inherited = Object.assign(Object.create({ writable }), { postId });
  window.wp.data.dispatch("core/editor").updateEditorSettings({ wphx_task_panel_post_meta: inherited });
}, answer);
await expect(panelButton(admin, "Task details")).toHaveCount(0);
await answerWith({ postId: task.id, writable: [7, "_task_panel_due"] });
await expect(controls.due).toBeVisible();
await expect(controls.done).toHaveCount(0);
await expect(controls.estimate).toHaveCount(0);
await answerWith(answer);
await expect(controls.estimate).toBeVisible();

// The administrator may write both review fields.
const adminReview = await openEditor(admin, `/wp-admin/post-new.php?post_type=${REVIEW}`, "Review");
await openPanel(admin, "Review");
await expect(admin.getByRole("spinbutton", { name: "Score", exact: true })).toHaveValue("0");
assert.deepEqual(await axeViolations(admin, await own(admin, "Review")), []);
await walk(admin, "Review", ['spinbutton "Score"', 'spinbutton "Votes"']);
// The task panel shows only in a task's editor: not in a review's, and not in a core post's, where both panels' editor
// plugins are registered, and the post's own tab is open.
await expect(panelButton(admin, "Task details")).toHaveCount(0);
const corePost = await openEditor(admin, "/wp-admin/post-new.php", "Post");
assert.equal(corePost.type, "post");
assert.deepEqual(
  await admin.evaluate((names) => names.map((name) => window.wp.plugins.getPlugin(name) !== undefined), [TASK_PANEL, REVIEW_PANEL]),
  [true, true],
);
await expect(admin.getByRole("tab", { name: "Post", exact: true })).toHaveAttribute("aria-selected", "true");
await expect(panelButton(admin, "Task details")).toHaveCount(0);
await expect(panelButton(admin, "Review")).toHaveCount(0);

// A stored value that the REST schema refuses, such as an estimate outside the Int range, reads as null, and the
// panel shows the field's default. A change of another field saves with 200 and leaves that row as it is: WordPress
// answers a save of null for such a value with 500 (rest_invalid_stored_value).
const adoptedTask = await openEditor(admin, `/wp-admin/post.php?post=${adopted}&action=edit`, "Task");
assert.deepEqual(adoptedTask, { id: adopted, type: TASK });
await openPanel(admin, "Task details");
assert.deepEqual(await meta(admin), { _task_panel_due: "", _task_panel_done: false, _task_panel_estimate: null });
await expect(controls.estimate).toHaveValue("1");
await expect(controls.estimate).toHaveAccessibleDescription(FALLBACK);
await controls.due.fill("2027-03-01");
await expect(controls.due).toHaveValue("2027-03-01");
await expect(controls.estimate).toHaveAccessibleDescription(FALLBACK);
const adoptedSave = admin.waitForResponse(
  (response) => response.request().method() === "POST" && new RegExp(`/wp/v2/${TASK}/${adopted}(?=$|[?&])`).test(decodeURIComponent(response.url())),
);
await admin.evaluate(() => window.wp.data.dispatch("core/editor").savePost());
assert.equal((await adoptedSave).status(), 200, "the save of the task with an estimate outside the Int range failed");
await admin.waitForFunction(
  () => !window.wp.data.select("core/editor").isSavingPost() && !window.wp.data.select("core/editor").isEditedPostDirty(),
  undefined,
  { timeout: 60_000 },
);
// The row is as it was: the REST API still reads it as null, not as the default of a deleted row.
const adoptedEstimate = await admin.evaluate(
  ({ type, id }) => window.wp.apiFetch({ path: `/wp/v2/${type}/${id}?context=edit` }).then((post) => post.meta._task_panel_estimate),
  { type: TASK, id: adopted },
);
assert.equal(adoptedEstimate, null, "the save of the due date changed the stored estimate");
await expect(controls.estimate).toHaveAccessibleDescription(FALLBACK);
// An invalid draft needs the number error instead. Only a different valid number replaces the row.
await controls.estimate.fill("2.5");
await expect(controls.estimate).toHaveAccessibleDescription(HELP);
await expect(admin.getByText(FALLBACK, { exact: true })).toHaveCount(0);
// Retyping the displayed default clears the error without editing the record.
await controls.estimate.fill("1");
await expect(controls.estimate).toHaveAccessibleDescription(FALLBACK);
assert.equal(await admin.evaluate(() => window.wp.data.select("core/editor").isEditedPostDirty()), false);
await controls.estimate.fill("7");
await expect(controls.estimate).toHaveValue("7");
await expect(controls.estimate).toHaveAccessibleDescription("");
await save(admin);

// The chore panel: the plugin's own controls of the room and the effort, the panel's toggle of the urgent flag, and no
// control of the hidden archived flag, whose value the post still has.
const chore = await openEditor(admin, `/wp-admin/post-new.php?post_type=${CHORE}`, "Chore");
assert.equal(chore.type, CHORE);
await openPanel(admin, "Chore details");
const choreControls = choreFields(admin);
await choreShows(admin, { room: "", effort: 1, urgent: false });
await expect(admin.getByText("Where the chore is done.", { exact: true })).toBeVisible();
await expect(choreControls.archived).toHaveCount(0);
await expect(admin.locator(".components-panel__body", { has: panelButton(admin, "Chore details") })).not.toContainText("Archived");
await admin.evaluate(() => window.wp.data.dispatch("core/editor").editPost({ title: "Clean the kitchen" }));
// Each change through a control of the plugin's own is an undo level, as through the panel's own controls.
const choreAnswer = await admin.evaluate(() => window.wp.data.select("core/editor").getEditorSettings().wphx_task_panel_post_meta);
await answerWith({ postId: chore.id, writable: [7, "_task_panel_room", null] });
await expect(choreControls.urgent).toHaveCount(0);
await choreControls.room.fill("Garage");
await expect(choreControls.room).toHaveValue("Garage");
await answerWith(choreAnswer);
await choreShows(admin, { room: "Garage", effort: 1, urgent: false });
// The room control has state of its own (useState): its note shows after the Kitchen button, and stays while the
// panel renders again for the other edits, as a component's state does.
await expect(choreControls.note).toHaveText("");
await choreControls.kitchen.click();
await choreShows(admin, { room: "Kitchen", effort: 1, urgent: false });
await expect(choreControls.note).toHaveText("Set to the kitchen.");
await choreControls.more.click();
await choreShows(admin, { room: "Kitchen", effort: 2, urgent: false });
await choreControls.more.click();
await choreShows(admin, { room: "Kitchen", effort: 3, urgent: false });
await expect(choreControls.note).toHaveText("Set to the kitchen.");
await choreControls.urgent.check();
await choreShows(admin, { room: "Kitchen", effort: 3, urgent: true });
await undo.click();
await choreShows(admin, { room: "Kitchen", effort: 3, urgent: false });
await undo.click();
await choreShows(admin, { room: "Kitchen", effort: 2, urgent: false });
await undo.click();
await choreShows(admin, { room: "Kitchen", effort: 1, urgent: false });
await undo.click();
await choreShows(admin, { room: "Garage", effort: 1, urgent: false });
await redo.click();
await redo.click();
await redo.click();
await redo.click();
await choreShows(admin, { room: "Kitchen", effort: 3, urgent: true });
assert.deepEqual(await history(admin), { undo: true, redo: false });
// A closed set shows as a list of its constants, with their labels, in the type's order. Each choice is an undo level.
assert.deepEqual(await choreControls.day.locator("option").allTextContents(), ["Any day", "Workday", "Weekend only"]);
await choreControls.day.selectOption({ label: "Weekend only" });
await choreShows(admin, { room: "Kitchen", effort: 3, urgent: true, day: "weekend" });
// The plugin's own control of one reads and sets the constants.
await choreControls.nextBackup.click();
await choreShows(admin, { room: "Kitchen", effort: 3, urgent: true, day: "weekend", backup: "workday" });
await undo.click();
await undo.click();
await choreShows(admin, { room: "Kitchen", effort: 3, urgent: true });
await redo.click();
await redo.click();
await choreShows(admin, { room: "Kitchen", effort: 3, urgent: true, day: "weekend", backup: "workday" });
await save(admin);
await openEditor(admin, `/wp-admin/post.php?post=${chore.id}&action=edit`, "Chore");
await expect(panelButton(admin, "Chore details")).toHaveAttribute("aria-expanded", "true");
await choreShows(admin, { room: "Kitchen", effort: 3, urgent: true, day: "weekend", backup: "workday" });
// A new editor has a new control: its state starts again.
await expect(choreControls.note).toHaveText("");
// axe leaves to a person whether "-" and "+" are words that the name must have. They are signs, so the names are right.
assert.deepEqual(await axeViolations(admin, await own(admin, "Chore details")), [
  await undecidedDay(admin),
  'label-content-name-mismatch (undecided): button[aria-label="One hour less"]',
  'label-content-name-mismatch (undecided): button[aria-label="One hour more"]',
]);
await walk(admin, "Chore details", [
  'textbox "Room"',
  'button "Kitchen"',
  'button "One hour less"',
  'button "One hour more"',
  'checkbox "Urgent"',
  'combobox "Day"',
  'button "Next backup day"',
]);

// The effort's `set` writes only an Int in 32 bits: one hour more than 2147483647 writes nothing, so one hour less then
// gives 2147483646, one undo level. The chore is archived, the field that the panel hides: it has no control, and the
// save sends the value that the editor loaded.
const largestChore = await openEditor(admin, `/wp-admin/post.php?post=${largest}&action=edit`, "Chore");
assert.deepEqual(largestChore, { id: largest, type: CHORE });
await choreShows(admin, { room: "", effort: 2147483647, urgent: false, archived: true, day: null });
await expect(choreControls.archived).toHaveCount(0);
await choreControls.more.click();
await expect(choreControls.hours).toHaveText("2147483647");
assert.deepEqual(await history(admin), { undo: false, redo: false }, "one hour more than 2147483647 made an edit");
assert.equal(await admin.evaluate(() => window.wp.data.select("core/editor").isEditedPostDirty()), false);
await choreControls.less.click();
await choreShows(admin, { room: "", effort: 2147483646, urgent: false, archived: true, day: null });
await undo.click();
await choreShows(admin, { room: "", effort: 2147483647, urgent: false, archived: true, day: null });
assert.deepEqual(await history(admin), { undo: false, redo: true }, "one hour more than 2147483647 left an undo level");
await redo.click();
await choreShows(admin, { room: "", effort: 2147483646, urgent: false, archived: true, day: null });
await save(admin);

// The same closed set as an attribute of two blocks: each block's list offers its constants with their labels.
const canvas = admin.frameLocator('iframe[name="editor-canvas"]');
const DAYS = ["Any day", "Workday", "Weekend only"];
/** The blocks of the editor, all valid, as [name, day], and what each shows. */
async function dayBlocks(want) {
  const read = () =>
    admin.evaluate(() => window.wp.data.select("core/block-editor").getBlocks().map((block) => [block.name, block.attributes.day, block.isValid]));
  await expect.poll(read).toEqual(want.map(([name, day]) => [`task-panel/${name}`, day, true]));
  await expect(canvas.locator("p.day-note, p.day-badge")).toHaveText(want.map(([, , text]) => text));
}
const dayPost = await openEditor(admin, "/wp-admin/post-new.php", "Post");
await admin.evaluate(() => {
  const { createBlock } = window.wp.blocks;
  window.wp.data.dispatch("core/editor").editPost({ title: "Days" });
  window.wp.data.dispatch("core/block-editor").insertBlocks([createBlock("task-panel/day-note"), createBlock("task-panel/day-badge")]);
});
await dayBlocks([["day-note", "any", "Whenever"], ["day-badge", "workday", "Monday to Friday"]]);
const noteDay = canvas.getByRole("combobox", { name: "Day of the note", exact: true });
const badgeDay = canvas.getByRole("combobox", { name: "Day of the badge", exact: true });
assert.deepEqual(await noteDay.locator("option").allTextContents(), DAYS);
assert.deepEqual(await badgeDay.locator("option").allTextContents(), DAYS);
await expect(badgeDay).toHaveValue("workday");
await noteDay.selectOption({ label: "Workday" });
await badgeDay.selectOption({ label: "Weekend only" });
const chosenDays = [["day-note", "workday", "Monday to Friday"], ["day-badge", "weekend", "Saturday or Sunday"]];
await dayBlocks(chosenDays);
await admin.evaluate(() => window.wp.data.dispatch("core/editor").editPost({ status: "publish" }));
await save(admin);
await openEditor(admin, `/wp-admin/post.php?post=${dayPost.id}&action=edit`, "Post");
await dayBlocks(chosenDays);
await expect(noteDay).toHaveValue("workday");
await expect(badgeDay).toHaveValue("weekend");
// A stored day that is no word of the set is the default, and the blocks stay valid.
await openEditor(admin, `/wp-admin/post.php?post=${storedDays}&action=edit`, "Post");
const badgeDefault = ["day-badge", "workday", "Monday to Friday"];
await dayBlocks([["day-note", "any", "Whenever"], ["day-badge", "weekend", "Saturday or Sunday"], badgeDefault, badgeDefault, badgeDefault]);
// A save that changes no block keeps the post's text, unknown words too. One that changes any block writes them all
// again, without the unknown words: a block with the default has no attribute.
const storedText = () =>
  admin.evaluate((post) => window.wp.apiFetch({ path: `/wp/v2/posts/${post}?context=edit` }).then((found) => found.content.raw), storedDays);
const textBefore = await storedText();
assert.equal(textBefore.split('"sunday"').length, 3);
await admin.evaluate(() => window.wp.data.dispatch("core/editor").editPost({ title: "Stored days, renamed" }));
await save(admin);
assert.equal(await storedText(), textBefore, "a save that changes no block wrote the blocks");
await badgeDay.first().selectOption({ label: "Any day" });
await save(admin);
assert.deepEqual((await storedText()).match(/<!-- wp:.*?-->/g), [
  "<!-- wp:task-panel/day-note -->",
  '<!-- wp:task-panel/day-badge {"day":"any"} /-->',
  "<!-- wp:task-panel/day-badge /-->",
  "<!-- wp:task-panel/day-badge /-->",
  "<!-- wp:task-panel/day-badge /-->",
]);
await admin.goto(`${baseUrl}/?p=${dayPost.id}`, { waitUntil: "domcontentloaded" });
await expect(admin.locator("p.day-note")).toHaveText("Monday to Friday");
await expect(admin.locator("p.day-badge")).toHaveText("Open at the weekend");

// --- An editor, who may edit every task but not write its estimate.
const editor = await session("wordpresshx_editor");
await openEditor(editor, `/wp-admin/post.php?post=${task.id}&action=edit`, "Task");
const editorPanelsAtStart = await openPanels(editor);
assert.ok(!editorPanelsAtStart.includes(`${TASK_PANEL}/meta`), `the editor's panel starts open: ${editorPanelsAtStart}`);
await openPanel(editor, "Task details");
const editorControls = fields(editor);
await expect(editorControls.due).toHaveValue("2026-12-31");
await expect(editorControls.done).toBeChecked();
await expect(editorControls.estimate).toHaveCount(0);

// A new task stores no estimate; the editor changes its due date and saves.
const editorTask = await openEditor(editor, `/wp-admin/post-new.php?post_type=${TASK}`, "Task");
await expect(panelButton(editor, "Task details")).toHaveAttribute("aria-expanded", "true");
await expect(editorControls.estimate).toHaveCount(0);
await editor.evaluate(() => window.wp.data.dispatch("core/editor").editPost({ title: "Review the report" }));
// core-data merges an edit of `meta` into the post's whole meta object: an edit that names one key, as another
// plugin's code may make, leaves every key in the post's edits, which the block editor sends when it saves.
const mergedKeys = await editor.evaluate(({ type, id }) => {
  window.wp.data.dispatch("core").editEntityRecord("postType", type, id, { meta: { _task_panel_due: "2027-01-14" } });
  const edits = window.wp.data.select("core").getEntityRecordEdits("postType", type, id).meta;
  return Object.keys(edits).filter((key) => key.startsWith("_task_panel_")).sort();
}, { type: TASK, id: editorTask.id });
assert.deepEqual(mergedKeys, ["_task_panel_done", "_task_panel_due", "_task_panel_estimate"], "core-data kept only the edited meta key");
await expect(editorControls.due).toHaveValue("2027-01-14");
await editorControls.due.fill("2027-01-15");
await expect(editorControls.due).toHaveValue("2027-01-15");
await save(editor);
const editorSaveError = await editor.evaluate(() => window.wp.data.select("core/notices").getNotices().filter((notice) => notice.status === "error").map((notice) => notice.content));
assert.deepEqual(editorSaveError, [], "the editor's save showed an error");

// Both review fields need manage_options: the editor gets no panel, not an empty one.
const editorReview = await openEditor(editor, `/wp-admin/post-new.php?post_type=${REVIEW}`, "Review");
assert.equal(await editor.evaluate((name) => window.wp.plugins.getPlugin(name) !== undefined, REVIEW_PANEL), true, "the review panel is not registered");
// The panel has its answer, the post's and no field, before its absence is checked.
assert.deepEqual(
  await editor.evaluate(() => window.wp.data.select("core/editor").getEditorSettings().wphx_task_panel_post_meta),
  { postId: editorReview.id, writable: [] },
);
await expect(panelButton(editor, "Review")).toHaveCount(0);
await expect(editor.getByRole("spinbutton", { name: "Score", exact: true })).toHaveCount(0);
await expect(editor.getByRole("spinbutton", { name: "Votes", exact: true })).toHaveCount(0);
// The chore's effort needs manage_options: the editor sees the room's control of the plugin's own and the urgent
// toggle, and no effort control, as a field the user may not write has no control of any kind.
await openEditor(editor, `/wp-admin/post.php?post=${chore.id}&action=edit`, "Chore");
await openPanel(editor, "Chore details");
const editorChoreControls = choreFields(editor);
await expect(editorChoreControls.room).toHaveValue("Kitchen");
await expect(editorChoreControls.kitchen).toBeVisible();
await expect(editorChoreControls.urgent).toBeChecked();
await expect(editorChoreControls.effort).toHaveCount(0);
await expect(editorChoreControls.archived).toHaveCount(0);
assert.deepEqual(await axeViolations(editor, await own(editor, "Chore details")), [await undecidedDay(editor)]);

// With Custom Fields enabled, the second save of this review has two writers for one row.
// The first save gives both fields real rows. Reload so the classic box contains its own copy.
async function customFieldsSave(page, post) {
  assert.equal(await page.evaluate(() => window.wp.data.select("core/editor").getEditorSettings().enableCustomFields), true);
  const score = page.getByRole("spinbutton", { name: "Score", exact: true });
  const votes = page.getByRole("spinbutton", { name: "Votes", exact: true });
  await page.evaluate(() => window.wp.data.dispatch("core/editor").editPost({ title: "Two writers" }));
  await score.fill("2");
  await votes.fill("3");
  await save(page);
  assert.deepEqual(await openEditor(page, `/wp-admin/post.php?post=${post.id}&action=edit`, "Review"), post);
  await openPanel(page, "Rezension");
  await expect(score).toHaveValue("2");
  await expect(votes).toHaveValue("3");
  const row = page.locator("#postcustom tr").filter({ has: page.locator('input[value="review_votes"]') });
  await expect(row.locator("textarea")).toHaveValue("3");
  await expect(page.locator('#postcustom input[value="_task_panel_score"]')).toHaveCount(0);
  await score.fill("8");
  await votes.fill("9");
  await expect(row.locator("textarea")).toHaveValue("3");

  const order = [];
  const rest = new RegExp(`/wp/v2/${REVIEW}/${post.id}(?=$|[?&])`);
  const answer = page.waitForResponse((response) => {
    if (response.request().method() !== "POST" || !rest.test(decodeURIComponent(response.url()))) return false;
    order.push("REST response");
    return true;
  });
  const box = page.waitForRequest((request) => {
    const url = new URL(request.url());
    if (request.method() !== "POST" || url.pathname !== "/wp-admin/post.php" || !url.searchParams.has("meta-box-loader")) return false;
    order.push("Custom Fields request");
    return true;
  });
  const [response, request] = await Promise.all([answer, box, save(page)]);
  assert.deepEqual(order, ["REST response", "Custom Fields request"]);
  assert.equal(response.status(), 200);
  const sent = response.request().postDataJSON().meta;
  const saved = (await response.json()).meta;
  assert.deepEqual([sent._task_panel_score, sent.review_votes], [8, 9]);
  assert.deepEqual([saved._task_panel_score, saved.review_votes], [8, 9]);

  // Inspect only the meta rows. The multipart form also carries WordPress nonces.
  const form = await new Response(request.postDataBuffer(), { headers: { "content-type": request.headers()["content-type"] } }).formData();
  assert.equal(form.get("post_ID"), String(post.id));
  const keys = [...form].filter(([name, value]) => /^meta\[\d+\]\[key\]$/.test(name) && ["review_votes", "_task_panel_score"].includes(value));
  assert.deepEqual(keys.map(([, key]) => key), ["review_votes"]);
  const [[keyInput]] = keys;
  const previous = form.get(keyInput.replace("[key]", "[value]"));
  assert.equal(previous, "3");
  return { post: post.id, rest: [saved._task_panel_score, saved.review_votes], boxVotes: previous };
}

// The same untitled declaration shown as Review above gets its label from the plugin's German script catalog.
const translator = await session("wordpresshx_translator");
const review = await openEditor(translator, `/wp-admin/post-new.php?post_type=${REVIEW}`, "Review");
await openPanel(translator, "Rezension");
await expect(panelButton(translator, "Review")).toHaveCount(0);
await expect(translator.getByRole("spinbutton", { name: "Score", exact: true })).toHaveValue("0");
const translatedTitle = await panelButton(translator, "Rezension").innerText();
const customFields = await customFieldsSave(translator, review);

assert.deepEqual(pageErrors, [], "the editor raised page errors");
assert.deepEqual(consoleMessages, [], "the console logged errors or warnings");
await browser.close();

fs.writeFileSync(
  evidencePath,
  `${JSON.stringify(
    {
      check: "wordpresshx-meta-panel-v1",
      task: task.id,
      editorTask: editorTask.id,
      adminReview: adminReview.id,
      translatedTitle,
      customFields,
      editorReview: editorReview.id,
      adopted,
      chore: chore.id,
      largest,
      corePost: corePost.id,
      dayPost: dayPost.id,
      saves,
      invalidInt,
      hiddenBy,
      undoLevels: 3,
      consoleMessages: 0,
      outcome: "passed",
    },
    null,
    2,
  )}\n`,
);
