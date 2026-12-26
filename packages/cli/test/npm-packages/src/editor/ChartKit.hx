package shop.charts.editor;

/** A React component of the npm package chart-kit; `wphx build` checks the props against the package's own types. **/
@:jsRequire("chart-kit", "Sparkline")
extern function Sparkline(props:{values:Array<Float>, label:String}):BrowserNode;

/** A component of this project, which uses the npm package tone-names. **/
@:jsRequire("src/shop/charts/editor/ToneLine.tsx", "ToneLine")
extern function ToneLine(props:{tone:String}):BrowserNode;
