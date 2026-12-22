import assert from "node:assert/strict";
import fs from "node:fs";
import process from "node:process";

import { chromium } from "playwright";

// Reads the page of links that check_url_rule in scripts/scaffold/test-theme.py
// writes, and records the kind of link that Chromium resolves for each a.href:
//
// - "empty": the attribute is empty;
// - "fragment": the page itself, with a # part;
// - "path": another URL of the page's site;
// - the origin, such as "https://example.test", for any other http(s) URL;
// - "no link": the browser cannot parse the URL, so the link goes nowhere;
// - the scheme, such as "javascript:", for any other URL.
//
// It judges nothing: test-theme.py compares the kinds with those written by
// hand. Arguments: the page's URL and the evidence file.
const [pageUrl, evidencePath] = process.argv.slice(2);
assert.match(pageUrl, /^http:\/\/[a-z0-9-]+\/[a-z0-9.-]+$/);

const browser = await chromium.launch({ headless: true });
let kinds;
try {
  const page = await browser.newPage();
  const response = await page.goto(pageUrl, { waitUntil: "load" });
  assert.equal(response.status(), 200);
  assert.equal(page.url(), pageUrl);
  kinds = await page.evaluate(() =>
    [...document.querySelectorAll("a")].map((link) => {
      if (link.getAttribute("href") === "") return "empty";
      if (link.href.startsWith(`${location.href}#`)) return "fragment";
      if (!URL.canParse(link.href)) return "no link";
      if (link.protocol !== "http:" && link.protocol !== "https:") return link.protocol;
      return link.origin === location.origin ? "path" : link.origin;
    })
  );
} finally {
  await browser.close();
}

fs.writeFileSync(evidencePath, JSON.stringify({ outcome: "passed", kinds }, null, 2) + "\n");
