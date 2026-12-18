import assert from "node:assert/strict";
import fs from "node:fs";
import process from "node:process";

import { chromium } from "playwright";
import axe from "axe-core";

// Reads the theme of scripts/scaffold/test-theme.py, Quiet Press, in
// Chromium: its home page (index.php) and one post (single.php), each at a
// desktop and a phone width. On every page and width:
//
// - axe-core finds no serious or critical violation of WCAG 2 A and AA;
// - the first Tab focuses the shell's skip link, which is then visible, and
//   its target, #content, is the page's one main element;
// - the page does not scroll sideways (no horizontal overflow);
// - the landmarks come in the order banner (header), main, contentinfo
//   (footer).
//
// These layout checks are the only "visual" claim: the screenshots it saves
// are for a person to look at, and are compared with nothing.
// Arguments: the site, the post's path, and the evidence file.
const [baseUrl, postPath, evidencePath] = process.argv.slice(2);
assert.match(baseUrl, /^http:\/\/[a-z0-9-]+$/);
assert.match(postPath, /^\/\?p=[1-9][0-9]*$/);
assert.equal(axe.version, "4.10.2");

const browser = await chromium.launch({ headless: true });
const pages = [];
try {
  for (const [name, path] of [
    ["home", "/"],
    ["post", postPath],
  ]) {
    for (const viewport of [
      { width: 1280, height: 800 },
      { width: 390, height: 844 },
    ]) {
      const context = await browser.newContext({ viewport });
      const page = await context.newPage();
      const problems = [];
      page.on("pageerror", (error) => problems.push(error.message));
      const response = await page.goto(baseUrl + path, { waitUntil: "load" });
      assert.equal(response.status(), 200, `${name} at ${viewport.width}px`);

      await page.addScriptTag({ content: axe.source });
      const violations = await page.evaluate(async () => {
        const result = await window.axe.run(document, {
          runOnly: { type: "tag", values: ["wcag2a", "wcag2aa", "wcag21a", "wcag21aa"] },
        });
        return result.violations.map((violation) => ({
          id: violation.id,
          impact: violation.impact,
          targets: violation.nodes.map((node) => node.target),
        }));
      });
      const seriousOrCritical = violations.filter(({ impact }) => impact === "serious" || impact === "critical");
      assert.deepEqual(seriousOrCritical, [], `${name} at ${viewport.width}px`);

      await page.keyboard.press("Tab");
      const skip = await page.evaluate(() => {
        const active = document.activeElement;
        const box = active.getBoundingClientRect();
        const target = document.getElementById("content");
        return {
          isSkipLink: active.classList.contains("skip-link"),
          href: active.getAttribute("href"),
          text: active.textContent,
          visible: box.width > 1 && box.height > 1,
          targetIsMain: target !== null && target.tagName === "MAIN",
          mains: document.querySelectorAll("main").length,
        };
      });
      assert.deepEqual(
        skip,
        { isSkipLink: true, href: "#content", text: "Skip to content", visible: true, targetIsMain: true, mains: 1 },
        `${name} at ${viewport.width}px`
      );

      const layout = await page.evaluate(() => {
        const order = [...document.querySelectorAll("body header, body main, body footer")]
          .filter((element) => element.closest("main") === null || element.tagName === "MAIN")
          .map((element) => element.tagName.toLowerCase());
        return {
          overflow: document.documentElement.scrollWidth > window.innerWidth,
          order,
        };
      });
      assert.deepEqual(layout, { overflow: false, order: ["header", "main", "footer"] }, `${name} at ${viewport.width}px`);
      assert.deepEqual(problems, [], `${name} at ${viewport.width}px`);

      await page.screenshot({ path: `/work/tooling/${name}-${viewport.width}.png`, fullPage: true });
      pages.push({ name, width: viewport.width, moderateOrMinor: violations.map(({ id, impact }) => `${id}:${impact}`) });
      await context.close();
    }
  }
} finally {
  await browser.close();
}

fs.writeFileSync(
  evidencePath,
  JSON.stringify({ outcome: "passed", accessibility: { engine: `axe-core ${axe.version}` }, pages }, null, 2) + "\n"
);
