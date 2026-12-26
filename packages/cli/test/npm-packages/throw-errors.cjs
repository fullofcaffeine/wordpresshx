// Run an editor script as a browser does, at its address on a site, make three
// errors in the code of its block, and print the stack of each as JSON:
//
//   node throw-errors.cjs <editor.js> <address> <folder with node_modules/react>
//
// - haxe: the edit view gets no attributes;
// - typescript: the component of the project's .tsx file gets no props;
// - package: the npm component gets no values, and its own package fails.
const { createRequire } = require("node:module");
const fs = require("node:fs");
const vm = require("node:vm");

const [script, address, packages] = process.argv.slice(2);
const load = createRequire(`${packages}/package.json`);
const React = load("react");
const { renderToStaticMarkup } = load("react-dom/server");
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
vm.runInNewContext(fs.readFileSync(script, "utf8"), { window, console }, { filename: address });

const stackOf = (action) => {
  try {
    action();
  } catch (error) {
    return error.stack;
  }
  throw new Error("no error");
};
const { edit } = registered[0];
const [chart, tone] = edit({ attributes: { label: "Sales" }, setAttributes() {} }).props.children;
console.log(JSON.stringify({
  haxe: stackOf(() => edit({ setAttributes() {} })),
  typescript: stackOf(() => tone.type()),
  package: stackOf(() => renderToStaticMarkup(React.createElement(chart.type, { label: "Sales" }))),
}));
