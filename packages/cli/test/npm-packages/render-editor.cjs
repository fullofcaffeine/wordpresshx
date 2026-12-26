// Run an editor script as a page would, with one real React as WordPress's, and
// print the HTML of the edit view of the block that it registers:
//
//   node render-editor.cjs <editor.js> <folder with node_modules/react>
const { createRequire } = require("node:module");
const fs = require("node:fs");
const vm = require("node:vm");

const [script, packages] = process.argv.slice(2);
const load = createRequire(`${packages}/package.json`);
const React = load("react");
const registered = [];
const useBlockProps = (props) => props;
useBlockProps.save = (props) => props;

const window = {
  React,
  ReactDOM: load("react-dom"),
  ReactJSXRuntime: load("react/jsx-runtime"),
  wp: {
    blocks: { registerBlockType: (name, settings) => registered.push(settings) },
    blockEditor: { useBlockProps },
  },
};
vm.runInNewContext(fs.readFileSync(script, "utf8"), { window, console });

const { edit: Edit } = registered[0];
const view = React.createElement(Edit, { attributes: { label: "Sales" }, setAttributes() {} });
console.log(load("react-dom/server").renderToStaticMarkup(view));
