// Tries the keyboard check of accessibility.mjs, that a person sees which control has the focus, on small pages
// written by hand. It needs a browser and no WordPress. On each page Tab goes to "Before" and then to "Control"; the
// check must pass there, or say that nobody can see the focus.
import assert from "node:assert/strict";

import { chromium } from "playwright";

import { tabThrough } from "./accessibility.mjs";

// What wp-admin's forms.css gives a focused field that draws its focus elsewhere: only for the high contrast mode of
// Windows, which gives every outline a color.
const TRANSPARENT = "outline: 2px solid transparent;";
const BUTTON = '<button id="control">Control</button>';
const FIELD = '<input id="control" aria-label="Control" value="Some text">';

// The markup of SelectControl in @wordpress/components 32.2.0, with the styles that matter here: the ring is on the
// backdrop, the last child of the container, which lies over the select and takes no clicks.
const select = (ring) => `<style>
    .container { align-items: center; display: flex; position: relative; width: 240px }
    select { appearance: none; border: 0; box-shadow: none !important; height: 32px; width: 100% }
    select:focus { ${TRANSPARENT} }
    .suffix { pointer-events: none; position: absolute; right: 8px }
    .backdrop { border: 1px solid #949494; inset: 0; pointer-events: none; position: absolute }
    .container:focus-within .backdrop { ${TRANSPARENT} outline-offset: -2px; ${ring} }
  </style>
  <div class="container">
    <select aria-label="Control"><option>Monday</option><option>Sunday</option></select>
    <span class="suffix"><svg width="18" height="18"><path d="M2 6l7 7 7-7"/></svg></span>
    <div aria-hidden="true" class="backdrop"></div>
  </div>`;

const styled = (css, body) => `<style>#control { outline: 0; border: 1px solid #949494; background: #fff } ${css}</style>${body}`;

const SEEN = {
  "the browser's own ring": BUTTON,
  "a ring on the control": styled("#control:focus { box-shadow: 0 0 0 2px #2271b1 }", BUTTON),
  "a ring that fades in": styled("#control { transition: box-shadow 1s 1s } #control:focus { box-shadow: 0 0 0 2px #2271b1 }", BUTTON),
  "a ring beside an endless animation": styled(
    "@keyframes turn { to { rotate: 1turn } } i { animation: turn 1s infinite; display: inline-block } #control:focus { box-shadow: 0 0 0 2px #2271b1 }",
    `${BUTTON}<i>/</i>`
  ),
  "a ring on the parent": styled("div { padding: 4px; width: 200px } div:focus-within { outline: 2px solid #2271b1 }", `<div>${BUTTON}</div>`),
  "a ring on a later sibling that lies over the control": styled(
    `div { position: relative; width: 200px } b { inset: 0; pointer-events: none; position: absolute } #control:focus { ${TRANSPARENT} } #control:focus ~ b { box-shadow: 0 0 0 2px #2271b1 }`,
    `<div>${FIELD}<i></i><b></b></div>`
  ),
  "another background": styled("#control:focus { background: #dbe9f5 }", BUTTON),
  "a ring that a script draws": styled("", BUTTON.replace(">", ` onfocus="this.style.outline = '2px solid #2271b1'" onblur="this.style.outline = ''">`)),
  "a SelectControl": select("border-color: #3858e9; box-shadow: 0 0 0 0.5px #3858e9"),
};

const HIDDEN = {
  "no change at all": styled("", BUTTON),
  "a transparent outline": styled(`#control:focus { ${TRANSPARENT} }`, BUTTON),
  "a transparent outline on a field, whose text Tab selects": styled(`#control:focus { ${TRANSPARENT} }`, FIELD),
  "only the cursor of an empty field": styled(`#control:focus { ${TRANSPARENT} }`, FIELD.replace("Some text", "")),
  "a shadow with an alpha of 0": styled("#control:focus { box-shadow: 0 0 0 2px rgb(34 113 177 / 0) }", BUTTON),
  "a ring in the color of the page": styled("body { background: #fff } #control:focus { box-shadow: 0 0 0 2px #fff }", BUTTON),
  "a change elsewhere on the page": styled("p { margin-top: 60px } #control:focus ~ p { background: #2271b1 }", `${BUTTON}<p>Elsewhere</p>`),
  "a neighbor that changes all the time": styled(
    "",
    `${BUTTON}<output>0</output><script>
      const output = document.querySelector("output");
      const count = () => { output.value = Number(output.value) + 1; requestAnimationFrame(count) };
      count();
    </script>`
  ),
  // The ring that "Before" loses, on itself or on its label, is not the focus of the control.
  "only the ring that the control before it loses": styled("#before:focus, #before:focus + label { outline: 2px solid #2271b1 }", BUTTON),
  "a SelectControl without its ring": select(""),
};

const browser = await chromium.launch({ headless: true });
const wrong = [];
try {
  const page = await browser.newPage({ viewport: { width: 640, height: 320 } });
  const role = (body) => (body.includes("<select") ? "combobox" : body.includes("<input") ? "textbox" : "button");
  const check = async (name, body, seen) => {
    const stop = `${role(body)} "Control"`;
    await page.setContent(`<!doctype html><div style="margin-bottom: 4px"><input type="checkbox" id="before"><label for="before">Before</label></div>${body}`);
    await tabThrough(page, ['checkbox "Before"']);
    const message = await tabThrough(page, [stop]).then(
      () => null,
      (error) => error.message
    );
    const hidden = message?.startsWith(`nobody can see that ${stop} has the focus`) ?? false;
    if (seen ? message !== null : !hidden) wrong.push(`${name}: ${message ?? "the check saw a focus"}`);
    // The check takes the focus away for a moment. It must come back, with the text that Tab selected.
    const [active, selected] = await page.evaluate(() => {
      const element = document.activeElement;
      return [element.matches(":focus-visible") && element.id !== "before", element.value === "Some text" ? element.selectionEnd : null];
    });
    if (!active || (selected !== null && selected !== "Some text".length)) wrong.push(`${name}: the check did not put the focus back`);
  };
  for (const [name, body] of Object.entries(SEEN)) await check(name, body, true);
  for (const [name, body] of Object.entries(HIDDEN)) await check(name, body, false);
} finally {
  await browser.close();
}
assert.deepEqual(wrong, []);
console.log(`the focus check is right about ${Object.keys(SEEN).length} pages with a visible focus and ${Object.keys(HIDDEN).length} without`);
