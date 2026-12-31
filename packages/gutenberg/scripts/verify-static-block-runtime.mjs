import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import fs from "node:fs";
import path from "node:path";
import process from "node:process";
import { createRequire } from "node:module";

const [
  generatedRoot,
  metadataPath,
  planPath,
  outputPath,
  saveEffectsPath,
  commentAttributesPath,
  enumAttributesPath,
] = process.argv.slice(2);
for (const [label, value] of Object.entries({
  generatedRoot,
  metadataPath,
  planPath,
  outputPath,
  saveEffectsPath,
  commentAttributesPath,
  enumAttributesPath,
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
  `import assert from "node:assert/strict";
import fs from "node:fs";
import {
  createBlock,
  getBlockType,
  getSaveContent,
  parse,
  registerBlockType,
  serialize,
  switchToBlockType,
  unregisterBlockType,
  unstable__bootstrapServerSideBlockDefinitions as bootstrapBlocks,
} from "@wordpress/blocks";
import { Main as CalloutMain } from "./sdk061/fixture/Main";
import { RecipeViews } from "./save-effects/recipes/RecipeViews";
import { RecipeTags } from "./save-effects/recipes/RecipeTags";
import { Migrations } from "./save-effects/recipes/Migrations";
import { NoteViews } from "./save-effects/recipes/NoteViews";
import { Reads } from "./comment-reads/comments/Reads";
import { CommentValues } from "./comment-reads/wordpress/hx/gutenberg/block/_internal/CommentValues";
import { BadgeViews } from "./enum-attributes/panels/BadgeViews";
import { Main as EnumMain } from "./enum-attributes/panels/Main";

const metadata = JSON.parse(fs.readFileSync(process.argv[2], "utf8"));
const plan = JSON.parse(fs.readFileSync(process.argv[3], "utf8"));
// Run the generated deprecations through the same registration that ships.
bootstrapBlocks({ [metadata.name]: metadata });
CalloutMain.main();
const registered = getBlockType(metadata.name);
assert.ok(registered);
assert.equal(registered.apiVersion, 3);
assert.deepEqual(
  registered.deprecated.map((entry) => entry.apiVersion),
  plan.blocks[0].deprecations.map((entry) => entry.apiVersion),
);
assert.equal(Object.hasOwn(registered.deprecated[1], "apiVersion"), false);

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

// The same old save view ran without an automatic wrapper class under API v3.
const v3Bytes = '<!-- wp:wordpresshx/callout -->\\n<div class="wphx-callout-legacy"><p class="wphx-callout__message">Legacy bytes.</p></div>\\n<!-- /wp:wordpresshx/callout -->';
const [parsedV3] = parse(v3Bytes);
assert.equal(parsedV3.isValid, true);
// The migration returns a Haxe class instance. Compare its stored fields.
assert.deepEqual({ ...parsedV3.attributes }, { label: "NOTE", message: "Legacy bytes." });
assert.equal(serialize([parsedV3]), migratedBytes);
const [replayed] = parse(migratedBytes);
assert.equal(replayed.isValid, true);
assert.equal(serialize([replayed]), migratedBytes);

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
// WordPress can store whole numbers beyond the signed 32-bit range.
const [overflow] = parse(recipeCases.legacyOverflow.input);
assert.equal(overflow.isValid, true);
assert.equal(overflow.attributes.minutes, 0);
const updated = serialize([overflow]);
assert.equal(updated, recipeCases.legacyOverflow.migrated);
const [currentRecipe] = parse(updated);
assert.equal(currentRecipe.isValid, true);
assert.equal(serialize([currentRecipe]), updated);
unregisterBlockType(recipeCases.block);

// The recipe note: its 1.0.0 form saved the same markup as the current one,
// so WordPress finds a 1.0.0 note valid and migrates it only when the
// deprecation's isEligible says so. WordPress passes isEligible the
// attributes of the block comment as stored; each call is recorded, with
// a copy of what WordPress passed and the answer.
const noteCases = recipeCases.note;
const notePlan = recipePlan.blocks.find((block) => block.name === noteCases.block);
const eligibility = [];
const note = registerBlockType(noteCases.block, {
  title: "Recipe note",
  category: "text",
  attributes: notePlan.attributes,
  edit: NoteViews.edit,
  save: NoteViews.save,
  deprecated: [{
    attributes: notePlan.deprecations[0].attributes,
    save: NoteViews.legacySave,
    migrate: NoteViews.migrate,
    isEligible: (comment) => {
      const passed = JSON.parse(JSON.stringify(comment));
      const answer = NoteViews.isEligible(comment);
      eligibility.push({ comment: passed, answer });
      return answer;
    },
  }],
});
if (note === undefined) throw new Error("recipe note registration failed");
const parseNote = (input) => {
  eligibility.length = 0;
  const block = parse(input)[0];
  return {
    attributes: { ...block.attributes },
    isValid: block.isValid,
    eligibility: [...eligibility],
    serialized: serialize([block]),
  };
};
const notes = {
  current: noteCases.current.map((entry) => ({ name: entry.name, ...parseNote(entry.input) })),
  legacy: parseNote(noteCases.legacy.input),
};
unregisterBlockType(noteCases.block);

// Exercise the generated tag registration. The old block kept the original
// case, the migration lowercases it, and only the rendered text is uppercase.
const tagName = "wordpresshx/recipe-tags";
const tagPlan = recipePlan.blocks.find((block) => block.name === tagName);
bootstrapBlocks({
  [tagName]: { name: tagName, title: "Recipe tags", category: "text", apiVersion: 3, attributes: tagPlan.attributes },
});
RecipeTags.register();
const tagBlock = getBlockType(tagName);
assert.ok(tagBlock);
for (const sample of [
  {
    input: ["Tea", "tea", "Rice", "Tea"],
    stored: ["tea", "tea", "rice", "tea"],
    old: '<!-- wp:wordpresshx/recipe-tags {"previous":["Tea","tea","Rice","Tea"]} -->\\n<aside>Tags</aside>\\n<!-- /wp:wordpresshx/recipe-tags -->',
    current: '<!-- wp:wordpresshx/recipe-tags {"tags":["tea","tea","rice","tea"]} -->\\n<p>TEA|TEA|RICE|TEA</p>\\n<!-- /wp:wordpresshx/recipe-tags -->',
  },
  {
    input: [],
    stored: [],
    old: '<!-- wp:wordpresshx/recipe-tags -->\\n<aside>Tags</aside>\\n<!-- /wp:wordpresshx/recipe-tags -->',
    current: '<!-- wp:wordpresshx/recipe-tags -->\\n<p></p>\\n<!-- /wp:wordpresshx/recipe-tags -->',
  },
]) {
  const previous = Object.freeze(sample.input);
  const migrated = tagBlock.deprecated[0].migrate(Object.freeze({ previous }));
  assert.notEqual(migrated.tags, previous);
  assert.deepEqual(migrated.tags, sample.stored);
  const [converted] = parse(sample.old);
  assert.equal(converted.isValid, true);
  assert.deepEqual(converted.attributes.tags, sample.stored);
  Object.freeze(converted.attributes.tags);
  assert.equal(serialize([converted]), sample.current);
  const [reparsed] = parse(sample.current);
  assert.equal(reparsed.isValid, true);
  assert.equal(serialize([reparsed]), sample.current);
}
unregisterBlockType(tagName);

// Exercise the generated save on duplicate input as well as on the
// already distinct output of the migration. Each call gets a fresh map.
const indexName = "wordpresshx/recipe-index";
const indexPlan = recipePlan.blocks.find((block) => block.name === indexName);
bootstrapBlocks({
  [indexName]: { name: indexName, title: "Recipe index", category: "text", apiVersion: 3, attributes: indexPlan.attributes },
});
RecipeTags.registerIndex();
const indexBlock = getBlockType(indexName);
assert.ok(indexBlock);
const repeated = Object.freeze(["Tea", "constructor", "Tea", "__proto__", "", "toString", "constructor", "tea", "", "__proto__"]);
const distinct = ["Tea", "constructor", "__proto__", "", "toString", "tea"];
const indexHtml = "<p>Tea|constructor|__proto__||toString|tea</p>";
assert.equal(getSaveContent(indexName, Object.freeze({ tags: repeated })), indexHtml);
assert.equal(getSaveContent(indexName, { tags: [] }), "<p></p>");
const migrateIndex = indexBlock.deprecated[0].migrate;
assert.deepEqual(migrateIndex(Object.freeze({ previous: repeated })).tags, distinct);
assert.deepEqual(migrateIndex({ previous: [] }).tags, []);
// WordPress checks only the container. Membership must not turn these
// different values into the same key by converting them to strings.
assert.deepEqual(migrateIndex({ previous: [1, "1", ["Tea"], "Tea", 1] }).tags, [1, "1", ["Tea"], "Tea"]);
const previousIndex = '<!-- wp:wordpresshx/recipe-index {"previous":["Tea","constructor","Tea","__proto__","","toString","constructor","tea","","__proto__"]} -->\\n<aside>Tags</aside>\\n<!-- /wp:wordpresshx/recipe-index -->';
const currentIndex = '<!-- wp:wordpresshx/recipe-index {"tags":["Tea","constructor","__proto__","","toString","tea"]} -->\\n<p>Tea|constructor|__proto__||toString|tea</p>\\n<!-- /wp:wordpresshx/recipe-index -->';
for (const input of [previousIndex, currentIndex]) {
  const [parsed] = parse(input);
  assert.equal(parsed.isValid, true);
  assert.deepEqual(parsed.attributes.tags, distinct);
  assert.equal(serialize([parsed]), currentIndex);
}
unregisterBlockType(indexName);

// Every kind of read that isEligible can make from a block comment, on
// comments that hold each value, values of other types, and no object.
const commentCases = JSON.parse(fs.readFileSync(process.argv[6], "utf8"));
const commentReads = commentCases.cases.map((entry) => {
  const read = Reads.decode(entry.comment);
  // A caller can supply its own fallback, then edit the list it receives.
  const fallback = ["none"];
  const editable = CommentValues.strings(entry.comment, "tags", fallback);
  editable.push("changed");
  assert.deepEqual(fallback, ["none"], entry.name + " comment: unchanged fallback");
  assert.deepEqual(CommentValues.strings(entry.comment, "tags", fallback), entry.read.tags,
    entry.name + " comment: independent repeat read");
  return {
    name: entry.name,
    read,
    sharesTags: Array.isArray(entry.comment?.tags) && read.tags === entry.comment.tags,
  };
});

// Enum attributes: the registration that StaticBlock.register writes runs
// as it is, on the attributes of the block.json that it emits. WordPress
// holds the enums' @:wpValue strings; every result is what it holds.
const enumPlan = JSON.parse(fs.readFileSync(process.argv[7], "utf8"));
const enumCases = JSON.parse(fs.readFileSync(process.argv[8], "utf8"));
bootstrapBlocks(Object.fromEntries(enumPlan.blocks.map((block) => [
  block.name,
  { apiVersion: 3, title: block.name, category: "text", attributes: block.attributes },
])));
EnumMain.main();
const plain = (value) => JSON.parse(JSON.stringify(value));
const badge = getBlockType("wordpresshx/badge");
const writes = [];
const editBadge = (attributes) => badge.edit({
  name: "wordpresshx/badge",
  attributes,
  clientId: "badge",
  isSelected: true,
  setAttributes: (next) => writes.push(plain(next)),
});
const held = enumCases.edit.attributes;
const edited = editBadge(held);
const [state, ...buttons] = edited.props.children;
for (const button of buttons) button.props.onClick();
editBadge(held);
editBadge({ ...held, label: "Changed" });
const [first, again, changed] = BadgeViews.seen;
const missing = { tone: "tone-info" };
editBadge(missing);
editBadge({ ...missing });
const [noMarks, noMarksAgain] = BadgeViews.seen.slice(3);
const enums = {
  panelAttributes: enumPlan.blocks[0].attributes,
  saved: enumCases.saved.map((entry) => {
    const serialized = serialize([createBlock("wordpresshx/panel", entry.attributes)]);
    const parsed = parse(serialized)[0];
    return { serialized, isValid: parsed.isValid, replay: serialize([parsed]) };
  }),
  unknownValues: enumCases.unknownValues.map((entry) =>
    getSaveContent("wordpresshx/panel", createBlock("wordpresshx/panel", entry.attributes).attributes)),
  parsedUnknown: (({ isValid, attributes }) => ({ isValid, tone: attributes.tone }))(parse(enumCases.parsedUnknown.input)[0]),
  migrated: enumCases.migrated.map((entry) => {
    const block = parse(entry.input)[0];
    return { isValid: block.isValid, attributes: plain(block.attributes), serialized: serialize([block]) };
  }),
  edit: {
    text: state.props.children,
    writes: Object.fromEntries(buttons.map((button, index) => [button.props.className, writes[index]])),
    sameObject: first === again,
    sameList: first.marks === changed.marks,
    sameDefaultList: noMarks.marks === noMarksAgain.marks,
    heldUnchanged: plain(held),
  },
  transforms: enumCases.transforms.map((entry) => {
    const sources = entry.sources.map((attributes) => createBlock(entry.from, attributes));
    return switchToBlockType(sources, entry.to).map((block) => ({ name: block.name, attributes: plain(block.attributes) }));
  }),
};

// A closed set (Shelf): the constants are the words that WordPress holds.
const setCases = enumCases.closedSet;
const book = getBlockType("wordpresshx/book");
const setWrites = [];
const editBook = (attributes) => book.edit({
  name: "wordpresshx/book",
  attributes,
  clientId: "book",
  isSelected: true,
  setAttributes: (next) => setWrites.push(plain(next)),
}).props.children;
const [, options, ...bookButtons] = editBook(setCases.chosenFrom.attributes);
for (const button of bookButtons) button.props.onClick();
const closedSet = {
  attributes: enumPlan.blocks.find((block) => block.name === "wordpresshx/book").attributes,
  edited: setCases.views.map((entry) => editBook(entry.attributes)[0].props.children),
  saved: setCases.views.map((entry) =>
    getSaveContent("wordpresshx/book", createBlock("wordpresshx/book", entry.attributes).attributes)),
  options: options.props.children,
  value: bookButtons[0].props["aria-label"],
  writes: setWrites,
};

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
  notes,
  commentReads,
  enums,
  closedSet,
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
    commentAttributesPath,
    path.join(generatedRoot, "enum-attributes/static-block-plan.json"),
    enumAttributesPath,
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
const noteCases = recipeCases.note;
assert.deepEqual(
  result.notes.current.map((entry) => entry.name),
  noteCases.current.map((entry) => entry.name),
);
for (const [index, entry] of noteCases.current.entries()) {
  const actual = result.notes.current[index];
  assert.deepEqual(actual.attributes, entry.attributes, `${entry.name} note: attributes`);
  assert.equal(actual.isValid, true, `${entry.name} note: WordPress validation`);
  assert.deepEqual(actual.eligibility, entry.eligibility, `${entry.name} note: isEligible calls`);
  assert.equal(actual.serialized, entry.input, `${entry.name} note: replay`);
}
assert.deepEqual(result.notes.legacy.attributes, noteCases.legacy.attributes, "legacy note: migrated attributes");
assert.equal(result.notes.legacy.isValid, true, "legacy note: WordPress validation");
assert.deepEqual(result.notes.legacy.eligibility, noteCases.legacy.eligibility, "legacy note: isEligible calls");
assert.equal(result.notes.legacy.serialized, noteCases.legacy.migrated, "legacy note: migrated bytes");
const commentCases = JSON.parse(fs.readFileSync(commentAttributesPath, "utf8"));
assert.deepEqual(
  result.commentReads.map((entry) => entry.name),
  commentCases.cases.map((entry) => entry.name),
);
for (const [index, entry] of commentCases.cases.entries()) {
  const actual = result.commentReads[index];
  assert.deepEqual(actual.read, entry.read, `${entry.name} comment: reads`);
  assert.equal(actual.sharesTags, false, `${entry.name} comment: the tags read are a copy`);
}
const enumCases = JSON.parse(fs.readFileSync(enumAttributesPath, "utf8"));
assert.deepEqual(result.enums.panelAttributes, enumCases.panelAttributes);
for (const [index, entry] of enumCases.saved.entries()) {
  assert.deepEqual(
    result.enums.saved[index],
    { serialized: entry.serialized, isValid: true, replay: entry.serialized },
    `enum panel saved: ${entry.name}`,
  );
}
for (const [index, entry] of enumCases.unknownValues.entries()) {
  assert.equal(
    result.enums.unknownValues[index],
    `<section class="wp-block-wordpresshx-panel panel"><p class="panel__state">${entry.html}</p></section>`,
    `enum panel with an unknown value: ${entry.name}`,
  );
}
assert.deepEqual(result.enums.parsedUnknown, { isValid: true, tone: enumCases.parsedUnknown.tone });
for (const [index, entry] of enumCases.migrated.entries()) {
  assert.deepEqual(
    result.enums.migrated[index],
    { isValid: true, attributes: entry.attributes, serialized: entry.serialized },
    `enum panel migrated: ${entry.name}`,
  );
}
assert.deepEqual(result.enums.edit, {
  text: enumCases.edit.text,
  writes: enumCases.edit.writes,
  sameObject: true,
  sameList: true,
  sameDefaultList: true,
  heldUnchanged: enumCases.edit.attributes,
});
for (const [index, entry] of enumCases.transforms.entries()) {
  assert.deepEqual(
    result.enums.transforms[index],
    [{ name: entry.to, attributes: entry.attributes }],
    `enum transform: ${entry.name}`,
  );
}
const setCases = enumCases.closedSet;
assert.deepEqual(result.closedSet, {
  attributes: setCases.attributes,
  edited: setCases.views.map((entry) => entry.text),
  saved: setCases.views.map((entry) => `<p class="wp-block-wordpresshx-book">${entry.text}</p>`),
  options: setCases.options,
  value: setCases.chosenFrom.value,
  writes: setCases.writes,
}, "closed set");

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
      noteMigratedBytes: result.notes.legacy.serialized,
      replayByteExact: true,
    },
    null,
    2,
  )}\n`,
  "utf8",
);
console.log(fs.readFileSync(outputPath, "utf8"));
