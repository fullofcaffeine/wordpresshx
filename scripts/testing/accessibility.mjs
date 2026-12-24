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

/**
 * Whether a person can see that the element has the focus: two pictures of its box and the MARGIN around it, one with
 * the focus and one without, must differ. How the page draws the focus, and on which element, does not matter. A third
 * picture, with the focus again, must be the same as the first; otherwise something else changed the page meanwhile.
 * Playwright ends the CSS transitions and stops the animations for each picture. A page that is still settling gets two
 * seconds.
 */
async function showsFocus(page, element) {
  const end = Date.now() + 2_000;
  do {
    const box = await element.boundingBox();
    const clip = { x: box.x - MARGIN, y: box.y - MARGIN, width: box.width + 2 * MARGIN, height: box.height + 2 * MARGIN };
    const picture = () => page.screenshot({ clip, animations: "disabled", caret: "hide", style: NO_SELECTION });
    const focused = await picture();
    await element.evaluate((target) => target.blur());
    const plain = await picture();
    await element.evaluate((target) => target.focus({ preventScroll: true }));
    if (!plain.equals(focused) && focused.equals(await picture())) return true;
  } while (Date.now() < end);
  return false;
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
  const hidden = (await element.evaluate(outOfView)) ?? ((await showsFocus(page, element)) ? null : "it looks the same as without the focus");
  assert.equal(hidden, null, `nobody can see that ${expected} has the focus`);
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
