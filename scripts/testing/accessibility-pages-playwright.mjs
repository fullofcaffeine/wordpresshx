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

// Beside the control, a digit that changes all the time, and an edge that is drawn in two ways, a few steps of color
// apart, as the browser drew the round edge of a ToggleControl below a button (wordpresshx-khj.1.174).
const always = (work) => `<script>{ const work = () => { ${work}; requestAnimationFrame(work) }; work() }</script>`;
const COUNTER = `<output>0</output>${always('const output = document.querySelector("output"); output.value = (Number(output.value) + 1) % 10')}`;
const EDGE = `<hr style="border: 0; height: 2px; margin: 4px 0; width: 32px">${always(
  'document.querySelector("hr").style.background = Math.random() < 0.5 ? "rgb(174 186 246)" : "rgb(180 192 247)"'
)}`;
// Beside the control, a box that changes its color for every picture that the check takes, as a counter can that is as
// fast as the check.
const IN_STEP = `<hr style="border: 0; height: 12px; margin: 4px 0; width: 32px"><script>
  window.beforePicture = (number) => { document.querySelector("hr").style.background = number % 2 === 0 ? "#2271b1" : "#fff" };
</script>`;
const RING = "#control:focus { box-shadow: 0 0 0 2px #2271b1 }";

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
  "a ring beside a neighbor that changes all the time": styled(RING, `${BUTTON}${COUNTER}`),
  "a ring beside a neighbor that changes in step with the pictures": styled(RING, `${BUTTON}${IN_STEP}`),
  "a ring beside an edge that is drawn in two ways": styled(RING, `${BUTTON}${EDGE}`),
  "a ring on a control that moves for three seconds": styled(
    RING,
    `${BUTTON}<script>{
      const start = performance.now();
      const move = () => {
        const time = Math.min(performance.now() - start, 3000);
        document.querySelector("#control").style.marginLeft = time / 10 + "px";
        if (time < 3000) requestAnimationFrame(move);
      };
      move();
    }</script>`
  ),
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
  "an edge that is drawn in two ways": styled("", `${BUTTON}${EDGE}`),
  // The ring that "Before" loses, on itself or on its label, is not the focus of the control.
  "only the ring that the control before it loses": styled("#before:focus, #before:focus + label { outline: 2px solid #2271b1 }", BUTTON),
  "a SelectControl without its ring": select(""),
};

const SAME = "it looks the same as without the focus";
const CHANGES = "the page did not stop changing";
// A busy browser can leave the digit standing in all pictures of a round. Then the check saw no change, and says so
// rightly. It must not see a focus.
const COUNTING = { "a neighbor that changes all the time": styled("", `${BUTTON}${COUNTER}`) };
const CHANGING = {
  "a neighbor that changes in step with the pictures": styled("", `${BUTTON}${IN_STEP}`),
};

const browser = await chromium.launch({ headless: true });
const wrong = [];
try {
  const page = await browser.newPage({ viewport: { width: 640, height: 320 } });
  let pictures = 0;
  const screenshot = page.screenshot.bind(page);
  page.screenshot = async (options) => {
    pictures += 1;
    await page.evaluate((number) => window.beforePicture?.(number), pictures);
    return screenshot(options);
  };
  const role = (body) => (body.includes("<select") ? "combobox" : body.includes("<input") ? "textbox" : "button");
  // `reasons`: what the check may say when it finds no visible focus; none if it must find one.
  const check = async (name, body, reasons) => {
    const stop = `${role(body)} "Control"`;
    // setContent keeps the window, and so the script of the page before.
    await page.evaluate(() => delete window.beforePicture);
    await page.setContent(`<!doctype html><div style="margin-bottom: 4px"><input type="checkbox" id="before"><label for="before">Before</label></div>${body}`);
    await tabThrough(page, ['checkbox "Before"']);
    const message = await tabThrough(page, [stop]).then(
      () => null,
      (error) => error.message
    );
    const right = reasons.length === 0 ? message === null : reasons.some((reason) => message?.startsWith(`nobody can see that ${stop} has the focus: ${reason}`));
    if (!right) wrong.push(`${name}: ${message?.slice(0, 200) ?? "the check saw a focus"}`);
    // The check takes the focus away for a moment. It must come back, with the text that Tab selected.
    const [active, selected] = await page.evaluate(() => {
      const element = document.activeElement;
      return [element.matches(":focus-visible") && element.id !== "before", element.value === "Some text" ? element.selectionEnd : null];
    });
    if (!active || (selected !== null && selected !== "Some text".length)) wrong.push(`${name}: the check did not put the focus back`);
  };
  for (const [name, body] of Object.entries(SEEN)) await check(name, body, []);
  for (const [name, body] of Object.entries(HIDDEN)) await check(name, body, [SAME]);
  for (const [name, body] of Object.entries(COUNTING)) await check(name, body, [SAME, CHANGES]);
  for (const [name, body] of Object.entries(CHANGING)) await check(name, body, [CHANGES]);
} finally {
  await browser.close();
}
assert.deepEqual(wrong, []);
const [seen, unseen] = [SEEN, { ...HIDDEN, ...COUNTING, ...CHANGING }].map((pages) => Object.keys(pages).length);
console.log(`the focus check is right about ${seen} pages with a visible focus and ${unseen} without`);
