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

/** Keeps how each element and the parts around it look without the focus, for `hiddenFocus`. */
function rememberLooks(selector) {
  // The parts of the look that WordPress and browsers use to show the focus.
  window.wphxLook ??= (part) => {
    const style = getComputedStyle(part);
    const outline = style.outlineStyle === "none" || style.outlineWidth === "0px" ? "none" : style.outline;
    return [outline, style.boxShadow, style.borderColor, style.backgroundColor, style.textDecorationLine].join();
  };
  window.wphxLooks ??= new WeakMap();
  const active = document.activeElement;
  const around = (element) => [element.parentElement, element.previousElementSibling, element.nextElementSibling];
  for (const element of document.querySelectorAll(selector)) {
    if (element === active) continue;
    // A component may draw the focus on a neighbour or the parent, as ToggleControl does. A part that has or shows
    // the focus of the active element now changes when that loses it, which says nothing about `element`.
    const calm = around(element).filter(
      (part) => part !== null && (active === document.body || !(part.contains(active) || around(active).includes(part)))
    );
    window.wphxLooks.set(element, new Map([element, ...calm].map((part) => [part, window.wphxLook(part)])));
  }
}

/**
 * Why a person cannot see that the element has the focus, or null. Waits up to two seconds: a CSS transition may still
 * have to start, and during the view transition between two pages of wp-admin nothing is found at any point. A control
 * that is clipped away and leaves its focus to its label is refused too, although a person can see that focus.
 */
async function hiddenFocus(element) {
  const reason = () => {
    // The first line of a link that wraps.
    const box = element.getClientRects()[0] ?? element.getBoundingClientRect();
    const x = box.left + box.width / 2;
    const y = box.top + box.height / 2;
    if (box.width === 0 || box.height === 0 || x < 0 || y < 0 || x > innerWidth || y > innerHeight) return "it is outside the window";
    const top = document.elementFromPoint(x, y);
    if (!element.contains(top)) return `it is behind ${top?.outerHTML.slice(0, 80)}`;
    const before = window.wphxLooks.get(element);
    if (before === undefined) return "its look without the focus is unknown";
    const changed = ([part, look]) =>
      part.checkVisibility({ opacityProperty: true, visibilityProperty: true }) && window.wphxLook(part) !== look;
    return [...before].some(changed) ? null : "it looks the same as without the focus";
  };
  for (let wait = 0; wait < 40 && reason() !== null; wait += 1) await new Promise((done) => setTimeout(done, 50));
  return reason();
}

/**
 * The element with the focus must have the role and name `expected`, such as `button "Save"`, as Playwright computes
 * them, and must look different from the same element without the focus.
 */
async function focusIsOn(frame, expected) {
  const focused = frame.locator(":focus");
  let found = (await focused.count()) === 1 ? (await focused.ariaSnapshot()).split("\n")[0].replace(/^- /, "") : "nothing";
  // The snapshot is YAML, which quotes a name with a special character.
  const quoted = /^'((?:[^']|'')*)'/.exec(found);
  if (quoted !== null) found = quoted[1].replaceAll("''", "'");
  assert.ok(found === expected || found.startsWith(`${expected}:`) || found.startsWith(`${expected} [`), `the focus is on ${found}, not on ${expected}`);
  assert.equal(await focused.evaluate(hiddenFocus), null, `nobody can see that ${expected} has the focus`);
}

/** Presses Tab (or `key`) once for each expected stop, and checks that stop. */
export async function tabThrough(page, expected, { frame = page, key = "Tab" } = {}) {
  for (const stop of expected) {
    await frame.evaluate(rememberLooks, FOCUSABLE);
    await page.keyboard.press(key);
    await focusIsOn(frame, stop);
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
