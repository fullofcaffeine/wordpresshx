// Accessibility checks for the browser lanes: axe-core on one part of a page,
// and what a person who uses only the keyboard meets there.
//
// Each check takes a scope, a CSS selector for the part of the page that
// WordPressHx or its author's code wrote, so that WordPress's own menu, toolbar
// and editor are not judged. axe finds only the faults that a program can
// find. A pass does not mean that the page is accessible;
// docs/accessibility-checklist.md lists what a person must try.
import assert from "node:assert/strict";

import { expect as playwrightExpect } from "@playwright/test";
import axe from "axe-core";
// Playwright's own reader of its pictures; the lock file pins the version.
import playwrightBundle from "playwright-core/lib/utilsBundle";

assert.equal(axe.version, "4.10.2");
// A loaded machine can take longer than the locator assertions' default 5 seconds.
export const expect = playwrightExpect.configure({ timeout: 15_000 });

// WCAG 2.2 level A and AA, which WordPress's accessibility coding standards
// ask of new code. axe tags each rule with the version that introduced its
// criterion, so all five tags together are 2.2 AA.
const TAGS = ["wcag2a", "wcag2aa", "wcag21a", "wcag21aa", "wcag22aa"];
// Rules that these tags leave out. The first tests WCAG 2.5.3 (a button's
// name has the words on it) and is off only because axe calls it experimental.
// The others are axe's "best practice": a screen reader user moves by headings,
// so an empty one or a skipped level misleads. The other best practices are
// about a whole page (landmarks, one h1), which here is WordPress's.
const EXTRA_RULES = ["label-content-name-mismatch", "heading-order", "empty-heading"];

/**
 * What axe finds inside `scope`, of any impact: ["rule: element", ...], empty when axe finds nothing and leaves nothing
 * undecided.
 * `frame` is a page or, for the editor's canvas, its frame. Fails when nothing in the page matches the scope.
 */
export async function axeViolations(frame, scope) {
  if (!(await frame.evaluate(() => window.axe !== undefined))) {
    await frame.addScriptTag({ content: axe.source });
  }
  return frame.evaluate(
    async ({ scope, tags, extra }) => {
      const result = await window.axe.run(scope, {
        runOnly: { type: "tag", values: tags },
        rules: Object.fromEntries(extra.map((rule) => [rule, { enabled: true }])),
        elementRef: true,
      });
      // The one exclusion: axe measures a checkbox in a <label> without that label, which takes the click too.
      // WordPress's admin styles make the box itself 16 pixels wide.
      const labelled = (id, element) => id === "target-size" && element.matches("label :is([type=checkbox], [type=radio])");
      const list = (results, mark) =>
        results.flatMap(({ id, nodes }) =>
          nodes.filter(({ element }) => !labelled(id, element)).map(({ target }) => `${id}${mark}: ${target.join(" ")}`)
        );
      // What axe cannot decide, such as the contrast of text on a picture, is no pass: a person must look.
      return [...list(result.violations, ""), ...list(result.incomplete, " (undecided)")];
    },
    { scope, tags: TAGS, extra: EXTRA_RULES }
  );
}

/**
 * Sets one attribute of an element (null removes it), runs `check`, and puts the attribute back. The lanes break the
 * open page with it to show that a check reports the fault it is for.
 */
export async function whileBroken(locator, attribute, value, check) {
  const element = await locator.elementHandle();
  const change = (target, [name, text]) => {
    const before = target.getAttribute(name);
    if (text === null) target.removeAttribute(name);
    else target.setAttribute(name, text);
    return before;
  };
  const before = await element.evaluate(change, [attribute, value]);
  try {
    return await check();
  } finally {
    await element.evaluate(change, [attribute, before]);
  }
}

/** With the attribute changed, axe must report `rule` in the scope, and nothing else that it did not report before. */
export async function axeReports(frame, scope, rule, locator, attribute, value) {
  const before = await axeViolations(frame, scope);
  const broken = await whileBroken(locator, attribute, value, () => axeViolations(frame, scope));
  const found = broken.filter((violation) => !before.includes(violation));
  assert.deepEqual([...new Set(found.map((violation) => violation.split(":")[0]))], [rule], `with ${attribute}=${value} axe found: ${found}`);
}

/** With the attribute changed, `check` must fail with a message that has `message`. */
export async function failsWhileBroken(locator, attribute, value, message, check) {
  await assert.rejects(whileBroken(locator, attribute, value, check), (error) => {
    assert.ok(error.message.includes(message), `with ${attribute}=${value} the check failed for another reason: ${error.message}`);
    return true;
  });
}

const FOCUSABLE = "a[href], button, input, select, textarea, [tabindex]";

/**
 * Why no part of the element can be seen where it is, or null. Waits up to two seconds, because during the view
 * transition between two pages of wp-admin nothing is found at any point. A control that is clipped away and leaves its
 * focus to its label is refused too, although a person can see that focus.
 */
async function outOfView(element) {
  const reason = () => {
    // The first line of a link that wraps.
    const box = element.getClientRects()[0] ?? element.getBoundingClientRect();
    const x = box.left + box.width / 2;
    const y = box.top + box.height / 2;
    if (box.width === 0 || box.height === 0 || x < 0 || y < 0 || x > innerWidth || y > innerHeight) return "it is outside the window";
    const top = document.elementFromPoint(x, y);
    return element.contains(top) ? null : `it is behind ${top?.outerHTML.slice(0, 80)}`;
  };
  for (let wait = 0; wait < 40 && reason() !== null; wait += 1) await new Promise((done) => setTimeout(done, 50));
  return reason();
}

// How far around a control its focus may show, in CSS pixels. The widest ring of WordPress's own controls ends 4 pixels
// outside the control.
const MARGIN = 8;
// The text cursor (which Playwright hides) and the selected text are in a field, not around it: an empty field shows no
// selection, and the cursor blinks. Neither counts as a visible focus.
const NO_SELECTION = "::selection { background: transparent !important; color: inherit !important; }";

// A color that differs by no more than this, of 255 steps of red, green or blue, is the same color: a person does not
// see it as a ring, and the browser can smooth one round edge in two ways, up to 8 steps apart, for the same page.
const SAME_COLOR = 16;
// A round is this many pictures. The first has the focus; for each of the others a coin decides whether it has. So a
// change that has nothing to do with the focus, at any speed and also in step with the pictures, looks like the focus
// in a round only if 21 coins fall the way it changes: once in 2^21, or 2 million. No fixed order gives this for every
// change. If anything else was seen to change, a pixel must follow the focus through two rounds, 42 coins. Even with a
// different change in each of 30,000 pixels and 20 tries, that happens once in 7 million stops.
const PICTURES = 22;
// A page that goes on changing gets both: this many rounds, so that a slow machine takes enough pictures, and this many
// milliseconds, so that a fast one waits for the end of a change.
const CHANGING_ROUNDS = 5;
const CHANGING_TIME = 10_000;

/** Which pictures of a round have the focus, by chance; at least one has not. */
function drawOrder() {
  const order = Array.from({ length: PICTURES }, (_, picture) => picture === 0 || Math.random() < 0.5);
  return order.includes(false) ? order : drawOrder();
}

/**
 * Compares pictures of one place, pixel by pixel. `shown` says whether a pixel shows the focus: it has one color in all
 * pictures with the focus and another one in all pictures without. `changing` is the box around the pixels that differ
 * among pictures of the same state, or null. They show no focus: something else changes them, such as a notice.
 */
function comparePictures(pictures) {
  const states = [true, false].map((focused) => pictures.filter((picture) => picture.focused === focused).map((picture) => picture.image));
  const [[withFocus], [without]] = states;
  const { width, height } = withFocus;
  let shown = false;
  let [left, top, right, bottom] = [Infinity, Infinity, -1, -1];
  for (let pixel = 0; pixel < width * height; pixel += 1) {
    const differ = (one, other) => [0, 1, 2].some((color) => Math.abs(one.data[pixel * 4 + color] - other.data[pixel * 4 + color]) > SAME_COLOR);
    if (states.some((images) => images.some((image) => differ(images[0], image)))) {
      const [x, y] = [pixel % width, Math.floor(pixel / width)];
      [left, top, right, bottom] = [Math.min(left, x), Math.min(top, y), Math.max(right, x), Math.max(bottom, y)];
    } else {
      shown ||= differ(withFocus, without);
    }
  }
  return { shown, changing: right < 0 ? null : { left, top, width: right - left + 1, height: bottom - top + 1 } };
}

/**
 * Why a person cannot see that the element has the focus, or null. Pictures of its box and the MARGIN around it, some
 * with the focus and some without, must differ in a pixel that nothing else changes. How the page draws the focus, and
 * on which element, does not matter. Playwright ends the CSS transitions and stops the animations for each picture.
 * The answer has pictures, as data URLs, so that a log is enough to see what happened.
 */
async function hiddenFocus(page, element) {
  const end = Date.now() + CHANGING_TIME;
  const url = ({ png }) => `data:image/png;base64,${png.toString("base64")}`;
  let before = null;
  for (let round = 1; ; round += 1) {
    const box = await element.boundingBox();
    const clip = { x: box.x - MARGIN, y: box.y - MARGIN, width: box.width + 2 * MARGIN, height: box.height + 2 * MARGIN };
    const pictures = [];
    // Also when the state stays as it is, so that every picture takes the same steps.
    const put = (focused) => element.evaluate((target, on) => (on ? target.focus({ preventScroll: true }) : target.blur()), focused);
    for (const focused of drawOrder()) {
      await put(focused);
      const png = await page.screenshot({ clip, animations: "disabled", caret: "hide", style: NO_SELECTION });
      pictures.push({ focused, png, image: playwrightBundle.PNG.sync.read(png) });
    }
    await put(true);
    const { shown, changing } = comparePictures(pictures);
    if (changing === null && !shown) {
      return `it looks the same as without the focus: ${url(pictures[0])} ${url(pictures.find(({ focused }) => !focused))}`;
    }
    if (shown) {
      if (changing === null && round === 1) return null;
      // Only pictures of the same place can be compared with each other.
      if (before !== null && JSON.stringify(before.clip) === JSON.stringify(clip) && comparePictures([...before.pictures, ...pictures]).shown) return null;
    }
    if (changing !== null && round >= CHANGING_ROUNDS && Date.now() >= end) {
      const region = `${changing.width} by ${changing.height} pixels at ${clip.x + changing.left}, ${clip.y + changing.top}`;
      const last = pictures.slice(-5).map((picture) => `${picture.focused ? "with" : "without"} the focus ${url(picture)}`);
      return `the page did not stop changing in ${round} rounds of ${PICTURES} pictures, last in the ${region}: ${last.join(", ")}`;
    }
    before = { clip, pictures };
  }
}

/**
 * The element with the focus must have the role and name `expected`, such as `button "Save"`, as Playwright computes
 * them, and a person must see that it has the focus.
 */
async function focusIsOn(page, frame, expected) {
  const focused = frame.locator(":focus");
  let found = (await focused.count()) === 1 ? (await focused.ariaSnapshot()).split("\n")[0].replace(/^- /, "") : "nothing";
  // The snapshot is YAML, which quotes a name with a special character.
  const quoted = /^'((?:[^']|'')*)'/.exec(found);
  if (quoted !== null) found = quoted[1].replaceAll("''", "'");
  assert.ok(found === expected || found.startsWith(`${expected}:`) || found.startsWith(`${expected} [`), `the focus is on ${found}, not on ${expected}`);
  const element = await focused.elementHandle();
  const hidden = (await element.evaluate(outOfView)) ?? (await hiddenFocus(page, element));
  assert.ok(hidden === null, `nobody can see that ${expected} has the focus: ${hidden}`);
}

/** Presses Tab (or `key`) once for each expected stop, and checks that stop. */
export async function tabThrough(page, expected, { frame = page, key = "Tab" } = {}) {
  for (const stop of expected) {
    await page.keyboard.press(key);
    await focusIsOn(page, frame, stop);
  }
}

/**
 * On a wp-admin page that just loaded: to the start of `scope`, as a keyboard user goes, with WordPress's own skip
 * link past its menu. A notice that WordPress puts above the page, such as the one for a new version, may hold links.
 */
export async function skipToContent(page, scope) {
  await tabThrough(page, ['link "Skip to main content"']);
  await page.keyboard.press("Enter");
  const above = await page.evaluate(
    ({ scope, focusable }) => {
      const own = document.querySelector(scope);
      return [...document.querySelectorAll(`#wpbody-content :is(${focusable})`)].filter(
        (element) => element.tabIndex >= 0 && element.checkVisibility({ visibilityProperty: true }) && element.compareDocumentPosition(own) === Node.DOCUMENT_POSITION_FOLLOWING
      ).length;
    },
    { scope, focusable: FOCUSABLE }
  );
  for (let stop = 0; stop < above; stop += 1) await page.keyboard.press("Tab");
}
