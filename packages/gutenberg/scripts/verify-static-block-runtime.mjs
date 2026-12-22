import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import fs from "node:fs";
import path from "node:path";
import process from "node:process";
import { createRequire } from "node:module";

const [generatedRoot, metadataPath, planPath, outputPath, saveEffectsPath] =
  process.argv.slice(2);
for (const [label, value] of Object.entries({
  generatedRoot,
  metadataPath,
  planPath,
  outputPath,
  saveEffectsPath,
})) {
  assert.ok(value, `${label} is required`);
}

const require = createRequire(path.join(process.cwd(), "package.json"));
const webpack = require("webpack");
const babelLoader = require.resolve("babel-loader");
const scriptsRequire = createRequire(
  require.resolve("@wordpress/scripts/package.json"),
);
const babelPreset = scriptsRequire.resolve("@wordpress/babel-preset-default");
const transformTypeScript = require.resolve(
  "@babel/plugin-transform-typescript",
);

const setupPath = path.join(generatedRoot, "runtime-setup.js");
const probePath = path.join(generatedRoot, "runtime-probe.tsx");
const bundleRoot = path.join(generatedRoot, "runtime-bundle");
const bundlePath = path.join(bundleRoot, "probe.cjs");

fs.writeFileSync(
  setupPath,
  `const { JSDOM } = require("jsdom");
const dom = new JSDOM("<!doctype html><html><body></body></html>", { url: "http://localhost" });
globalThis.window = dom.window;
globalThis.document = dom.window.document;
Object.defineProperty(globalThis, "navigator", {
  configurable: true,
  value: dom.window.navigator,
});
globalThis.Node = dom.window.Node;
globalThis.Element = dom.window.Element;
globalThis.HTMLElement = dom.window.HTMLElement;
globalThis.DOMParser = dom.window.DOMParser;
globalThis.MutationObserver = dom.window.MutationObserver;
globalThis.File = dom.window.File;
globalThis.Blob = dom.window.Blob;
globalThis.getComputedStyle = dom.window.getComputedStyle;
`,
  "utf8",
);

fs.writeFileSync(
  probePath,
  `import fs from "node:fs";
import {
  createBlock,
  parse,
  registerBlockType,
  serialize,
  unregisterBlockType,
} from "@wordpress/blocks";
import { CalloutBlock } from "./sdk061/fixture/CalloutBlock";
import { RecipeViews } from "./save-effects/recipes/RecipeViews";
import { Migrations } from "./save-effects/recipes/Migrations";

const metadata = JSON.parse(fs.readFileSync(process.argv[2], "utf8"));
const plan = JSON.parse(fs.readFileSync(process.argv[3], "utf8"));
const oldSchema = plan.blocks[0].deprecations[0].attributes;
const deprecated = [{
  attributes: oldSchema,
  save: CalloutBlock.legacySave,
  migrate: CalloutBlock.migrate,
  isEligible: CalloutBlock.legacyIsEligible,
}];
const registered = registerBlockType(metadata, {
  edit: CalloutBlock.edit,
  save: CalloutBlock.save,
  deprecated,
});
if (registered === undefined) throw new Error("static block registration failed");

const current = createBlock("wordpresshx/callout", {
  label: "SHIP NOTE",
  message: "Typed bytes survive.",
});
const serializedCurrent = serialize([current]);
const parsedCurrent = parse(serializedCurrent)[0];
const serializedReplay = serialize([parsedCurrent]);

const missingDefault = createBlock("wordpresshx/callout", {
  message: "Defaulted label.",
});
const serializedDefault = serialize([missingDefault]);

const legacyBytes = '<!-- wp:wordpresshx/callout -->\\n<div class="wp-block-wordpresshx-callout wphx-callout-legacy"><p class="wphx-callout__message">Legacy bytes.</p></div>\\n<!-- /wp:wordpresshx/callout -->';
const parsedLegacy = parse(legacyBytes)[0];
const migratedBytes = serialize([parsedLegacy]);

const removed = unregisterBlockType("wordpresshx/callout");
if (removed === undefined) throw new Error("static block unregister failed");

// The recipe card: a save view and a migration in ordinary typed Haxe that
// the effect check admits. Each case is serialized
// twice, then parsed, which runs save again and compares (WordPress's block
// validation), and serialized once more. The legacy bytes are parsed, which
// migrates them, and serialized in the current form.
const recipePlan = JSON.parse(fs.readFileSync(process.argv[4], "utf8"));
const recipeCases = JSON.parse(fs.readFileSync(process.argv[5], "utf8"));
const recipe = registerBlockType(recipeCases.block, {
  title: "Recipe card",
  category: "text",
  attributes: recipePlan.blocks[0].attributes,
  edit: RecipeViews.edit,
  save: RecipeViews.save,
  deprecated: [{
    attributes: recipePlan.blocks[0].deprecations[0].attributes,
    save: Migrations.save,
    migrate: Migrations.migrate,
  }],
});
if (recipe === undefined) throw new Error("recipe card registration failed");
const recipes = recipeCases.cases.map((entry) => {
  const block = createBlock(recipeCases.block, entry.attributes);
  const first = serialize([block]);
  const second = serialize([block]);
  const parsed = parse(first)[0];
  return {
    name: entry.name,
    first,
    second,
    isValid: parsed.isValid,
    replay: serialize([parsed]),
  };
});
const recipeLegacy = parse(recipeCases.legacy.input)[0];
const recipeMigrated = {
  isValid: recipeLegacy.isValid,
  first: serialize([recipeLegacy]),
  second: serialize([recipeLegacy]),
};
unregisterBlockType(recipeCases.block);

process.stdout.write("\\nSDK061_RESULT=" + JSON.stringify({
  current: {
    attributes: parsedCurrent.attributes,
    isValid: parsedCurrent.isValid,
    serialized: serializedCurrent,
    replay: serializedReplay,
  },
  defaults: {
    attributes: missingDefault.attributes,
    serialized: serializedDefault,
  },
  legacy: {
    input: legacyBytes,
    attributes: parsedLegacy.attributes,
    isValid: parsedLegacy.isValid,
    migrated: migratedBytes,
  },
  recipes,
  recipeMigrated,
}, null, 2));
`,
  "utf8",
);

const configuration = {
  mode: "production",
  target: "node",
  devtool: "source-map",
  entry: [setupPath, probePath],
  output: {
    path: bundleRoot,
    filename: "probe.cjs",
    library: { type: "commonjs2" },
  },
  resolve: {
    extensions: [".tsx", ".ts", ".mjs", ".js", ".json"],
    fullySpecified: false,
  },
  module: {
    rules: [
      {
        test: /\.m?js$/,
        resolve: { fullySpecified: false },
      },
      {
        test: /\.tsx?$/,
        use: {
          loader: babelLoader,
          options: {
            presets: [babelPreset],
            plugins: [
              [
                transformTypeScript,
                { allExtensions: true, allowDeclareFields: true, isTSX: true },
              ],
            ],
          },
        },
      },
    ],
  },
};

await new Promise((resolve, reject) => {
  webpack(configuration, (error, stats) => {
    if (error) {
      reject(error);
      return;
    }
    if (stats?.hasErrors()) {
      reject(new Error(stats.toString({ all: false, errors: true })));
      return;
    }
    resolve();
  });
});

const run = spawnSync(
  process.execPath,
  [
    bundlePath,
    metadataPath,
    planPath,
    path.join(generatedRoot, "save-effects/static-block-plan.json"),
    saveEffectsPath,
  ],
  {
    encoding: "utf8",
    maxBuffer: 4 * 1024 * 1024,
  },
);
if (run.status !== 0) {
  // A thrown error prints the line of the minified bundle first: keep the readable lines.
  const readable = `${run.stderr ?? ""}`
    .split("\n")
    .filter((line) => line.length < 1000)
    .join("\n");
  throw new Error(`runtime probe failed with ${run.status}:\n${readable}`);
}
const raw = run.stdout;
const resultMarker = "SDK061_RESULT=";
const resultOffset = raw.lastIndexOf(resultMarker);
assert.notEqual(resultOffset, -1, "runtime probe omitted its result marker");
const result = JSON.parse(raw.slice(resultOffset + resultMarker.length));
assert.deepEqual(result.current.attributes, {
  label: "SHIP NOTE",
  message: "Typed bytes survive.",
});
assert.equal(result.current.isValid, true);
assert.equal(result.current.serialized, result.current.replay);
assert.deepEqual(result.defaults.attributes, {
  label: "NOTE",
  message: "Defaulted label.",
});
assert.equal(result.legacy.input.includes("wphx-callout-legacy"), true);
assert.deepEqual(result.legacy.attributes, {
  label: "NOTE",
  message: "Legacy bytes.",
});
assert.equal(result.legacy.isValid, true);
assert.equal(result.legacy.migrated.includes("wphx-callout-legacy"), false);
assert.equal(result.legacy.migrated.includes("<aside"), true);
const recipeCases = JSON.parse(fs.readFileSync(saveEffectsPath, "utf8"));
assert.deepEqual(
  result.recipes.map((entry) => entry.name),
  recipeCases.cases.map((entry) => entry.name),
);
for (const [index, entry] of recipeCases.cases.entries()) {
  const actual = result.recipes[index];
  assert.equal(actual.first, entry.serialized, `${entry.name}: saved bytes`);
  assert.equal(actual.second, actual.first, `${entry.name}: second save`);
  assert.equal(actual.isValid, true, `${entry.name}: WordPress validation`);
  assert.equal(actual.replay, actual.first, `${entry.name}: replay`);
}
assert.equal(result.recipeMigrated.isValid, true, "legacy recipe: WordPress validation");
assert.equal(result.recipeMigrated.first, recipeCases.legacy.migrated, "legacy recipe: migrated bytes");
assert.equal(result.recipeMigrated.second, result.recipeMigrated.first, "legacy recipe: second save");

fs.writeFileSync(
  outputPath,
  `${JSON.stringify(
    {
      check: "wordpresshx-sdk061-native-gutenberg-serialization-v1",
      currentBytes: result.current.serialized,
      defaultBytes: result.defaults.serialized,
      legacyBytes: result.legacy.input,
      migratedBytes: result.legacy.migrated,
      outcome: "passed",
      parser: "@wordpress/blocks 15.13.0",
      recipeBytes: result.recipes.map((entry) => entry.first),
      recipeMigratedBytes: result.recipeMigrated.first,
      replayByteExact: true,
    },
    null,
    2,
  )}\n`,
  "utf8",
);
console.log(fs.readFileSync(outputPath, "utf8"));
