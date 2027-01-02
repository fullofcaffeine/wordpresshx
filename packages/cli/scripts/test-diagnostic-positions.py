#!/usr/bin/env python3
"""Check that wphx reports Haxe errors and project warnings at their real file, line and column.

Run it after `npm --prefix packages/cli run build`:

    python3 packages/cli/scripts/test-diagnostic-positions.py [<wphx executable>]

The default executable is packages/cli/build/wphx.js, run with node. CI runs
this script in the cli lane of the haxe job, after the README quick start,
with the wphx that the quick start builds.

First, the parser on its own: the Haxe interpreter runs
test/haxe-report/src/haxereport/PrintReports.hx, which reads hand-written
Haxe 4.3 output (notes, multi-line messages, `lines a-b`, a positionless
error, codes in messages, generated and external files) and rewrites the
absolute paths in hand-written messages (PathText), and its output must
equal test/haxe-report/expected/reports.txt.

Then twelve real compiles, each a `wphx check` that fails, run once with
`--json` and once for a terminal:

- a type error in a project file, with Haxe's note about the argument;
- an error that the WordPress.plugin macro reports (an inline hook callback),
  with that check's own code, problem and fix;
- a WordPress.plugin check with its own code (an http updateUri): the
  diagnostic's `code` is that code, `problem` its problem, its only
  remediation the check's fix, `reference` the README's entry for the code,
  and `errors` the error with its code and fix, in JSON and on the terminal;
- two errors with codes, from a project macro that stands in for a check
  reporting several: each prints its own fix under it on the terminal, and
  `errors` carries both;
- a parse error;
- a project macro's warning of two lines, then its error at another place;
- an override whose note points into Haxe's standard library;
- a macro whose exception quotes the absolute paths of a standard-library
  file and of a project file;
- code that only the private PHP compile sees (WPHX5200);
- an error in the editor package, which Genes compiles;
- an override in the editor package whose note points into a Haxe library
  (tink_core);
- code in the markup package that reflaxe.php refuses.

The first nine change files of a plugin that `wphx new plugin` creates; the
last three add a module the test owns to a copy of the files Git tracks in
examples/first-vertical (the editor cases also import it in CardEditor.hx,
after the package line), so edits to the example cannot move them.
Each expected position is written here by hand from the source line the case
writes (Haxe counts columns from 1, in code points, a tab as one column, and
the end column is the one after the range). The JSON diagnostic must carry
that position in `source`, and its notes their own positions. Every event of
the run must pass `validate_cli_run` of scripts/project-cli/test-contract.py:
the closed validator for schemas/cli-event.schema.json and the path rules of
each source (no absolute path: a standard-library file is `<haxe-std>/...`).
No string of any JSON event of the run, its
`message`, `problem`, `errors`, notes and remediations included, may hold an
absolute path, the home folder or the test's temporary folder: the paths in
a message are named as `source` names them. The terminal output must be
exactly the hand-written lines, which start with `path:line:column:`; there,
a file outside the project, and an absolute path that a message quotes, keep
their absolute paths.

The same path rule applies to `wphx doctor --json` and a command that
finds no project directory. Successful compiles check a sidebar warning
and two hook warnings at the quoted names in the plugin.
"""

from __future__ import annotations

import importlib.util
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

PACKAGE = Path(__file__).resolve().parents[1]
REPOSITORY = PACKAGE.parents[1]
EXAMPLE = REPOSITORY / "examples/first-vertical"
STAGE = "haxe-typing-and-plan"
FIX = "  fix: Fix the reported Haxe source error and rerun the command."
MARKUP_FIX = "  fix: Fix the reported Haxe source error; code in the markup package must be code reflaxe.php compiles."

WARNING_SIDEBAR = """package pos.check;

import pos.check.editor.Panel;
import wordpresshx.WordPress;

final class Site {
\tpublic static final definition = WordPress.plugin({
\t\tpostTypes: [PostTypes.of(Task)],
\t\teditor: [Editor.sidebar(Panel.render, {title: "Tasks", postTypes: ["pos_check_task", "shop_order"]})]
\t});
}
"""

WARNING_PANEL = """package pos.check.editor;

final class Panel {
\tpublic static function render():ReactNode {
\t\treturn <p>Tasks</p>;
\t}
}
"""

SITE_HEADER = "package pos.check;\n\nimport wordpresshx.WordPress;\n\nfinal class Site {\n"

WARNING_HOOKS = SITE_HEADER + """\tpublic static final added:ActionHook<(objectId:Int, ttId:Int) -> Void> = Hook.declareAction("add_term_relationship");
\tpublic static final count:FilterHook<(items:Int) -> Int> = Hook.declareFilter("dashboard_secondary_items");

\tpublic static final definition = WordPress.plugin({
\t\thooks: [Hook.action(added, Site.onAdded), Hook.filter(count, Site.limit)]
\t});

\tpublic static function onAdded(objectId:Int, ttId:Int):Void {}

\tpublic static function limit(items:Int):Int {
\t\treturn items > 5 ? 5 : items;
\t}
}
"""

# (case, project, file, source change, expected source, expected stderr lines)
TYPE_ERROR = SITE_HEADER + (
    "\tpublic static final definition = WordPress.plugin();\n"
    "\n"
    "\tstatic function count():Null<Int> {\n"
    "\t\treturn Std.parseInt(42);\n"
    "\t}\n"
    "}\n"
)
MACRO_ERROR = SITE_HEADER + (
    "\tpublic static final definition = WordPress.plugin({hooks: [Hook.action(Hooks.init, Site.ping)]});\n"
    "\n"
    "\tpublic static inline function ping():Void {}\n"
    "}\n"
)
CODED_ERROR = SITE_HEADER + (
    '\tpublic static final definition = WordPress.plugin({updateUri: "http://updates.example.com/pos-check/"});\n'
    "}\n"
)
TWO_CHECKS = SITE_HEADER + (
    "\tpublic static final definition = WordPress.plugin();\n"
    "\n"
    "\tstatic function use():Void {\n"
    "\t\tTwice.refuse(1, 2);\n"
    "\t}\n"
    "}\n"
)
# Stands in for a check of the project API that reports several errors and goes
# on typing (Context.reportError), as the block wrapper root rule does.
TWICE_MACRO = (
    "package pos.check;\n"
    "\n"
    "import haxe.macro.Context;\n"
    "import haxe.macro.Expr;\n"
    "\n"
    "final class Twice {\n"
    "\tpublic static macro function refuse(first:Expr, second:Expr):Expr {\n"
    '\t\tContext.reportError("WPHX7006: `WordPress.plugin` sets `hooks` twice. Fix: Remove one of the two `hooks` fields.", first.pos);\n'
    '\t\tContext.reportError("WPHX7011: `WordPress.plugin` sets `restNamespace` but declares no routes. Fix: Remove `restNamespace`.", second.pos);\n'
    "\t\treturn macro null;\n"
    "\t}\n"
    "}\n"
)
CHECK_REFERENCE = "https://github.com/fullofcaffeine/wordpresshx/blob/main/packages/cli/README.md#"
OLD_REFUSAL = SITE_HEADER.replace("final class", "import wordpresshx.api.Post;\nimport wordpresshx.api.Posts;\n\nfinal class").replace("WordPress;\n\nimport", "WordPress;\nimport") + (
    "\tpublic static final definition = WordPress.plugin();\n"
    "\n"
    "\tpublic static function trash(id:Int):Bool {\n"
    "\t\treturn switch Posts.trash(Posts.find(Post, id)) {\n"
    "\t\t\tcase Removed: true;\n"
    "\t\t\tcase Refused | Failed: false;\n"
    "\t\t}\n"
    "\t}\n"
    "}\n"
)
OLD_FAILURE = OLD_REFUSAL.replace("Refused | Failed", "Refused(_) | Failed").replace("trash(Posts.find(Post, id))", 'update(Posts.find(Post, id), {title: ""})').replace(
    "Removed", "Updated(_)"
)
OLD_CREATE = OLD_FAILURE.replace("update(Posts.find(Post, id), ", "create(Post, ").replace("Updated", "Created").replace("Failed", "Failed(null)")
DATE_TEXT = OLD_REFUSAL[: OLD_REFUSAL.index("\tpublic static function trash")] + (
    "\tpublic static function day(id:Int):String {\n"
    "\t\treturn READ;\n"
    "\t}\n"
    "}\n"
)
NULLS = """package pos.check;

import wordpresshx.api.Post;
import wordpresshx.api.Posts;
import wordpresshx.api.RenderedContent;

final class Nulls {
	static var counter:Int;

	final name:String;

	public function new() {
		show();
		name = "";
	}

	function show():Void {}

	static function field(id:Int):String {
		return Posts.find(Post, id).title;
	}

	static function text(id:Int):String {
		return Posts.storedContent(Posts.find(Post, id));
	}

	static function record(id:Int):{final id:Int; final content:RenderedContent;} {
		return {id: id, content: Posts.renderedContent(Posts.find(Post, id))};
	}

	static function other(post:Post, day:Null<String>):{final content:Null<RenderedContent>; final day:String;} {
		return {content: Posts.renderedContent(post), day: day};
	}

	static function joined(first:Null<String>, second:Null<String>):String {
		if (first == null || second == null) return "";
		return first + second;
	}

	static function cases(value:Null<String>):String {
		return switch value {
			case null: "";
			case given: given;
		}
	}

	static function greeting(post:Post, name:Null<String>, count:Null<Int>):String {
		var text = "Hello " + count;
		text += name;
		return '$text and ${Posts.storedContent(post)}';
	}

	static function dated(name:Null<String>, day:Null<Date>):String {
		return name + day;
	}

	static function listed(form:{final ?names:Array<String>;}):Array<Int> {
		final names = form.names;
		final long = form.names.filter(name -> name.length > 3);
		final all = names.map(name -> name.length);
		return form.names.map(name -> name.length);
	}

	static function looped(form:{final ?names:Array<String>;}):Void {
		for (name in form.names) counter += name.length;
	}
}
"""
# What the README says to write instead, and code that needs nothing.
NULLS_HANDLED = """package pos.check;

import wordpresshx.api.Post;
import wordpresshx.api.PostDate;
import wordpresshx.api.PostStatus;
import wordpresshx.api.Posts;

typedef Form = {
	final title:String;
	final ?note:String;
	final ?when:String;
}

final class Fine {
	static var latest:Null<String> = null;
	static var counter = 0;
	static final labels:Map<PostStatus, String> = [Draft => "Draft"];

	public var last:Null<String> = null;
	public var list:Null<Array<String>> = null;

	final name:String;
	final sizes:Map<String, Int>;

	public function new(name:String, ?start:Int) {
		this.name = name;
		sizes = [];
		add(name, start ?? 0);
	}

	public function add(key:String, by:Int):Void {
		sizes[key] = (sizes[key] ?? 0) + by;
	}

	public function shown():String {
		return if (last != null) last else name;
	}

	public static function saved(id:Int):Void {
		counter++;
		latest = 'post $id';
	}

	static function newest():String {
		final text = latest;
		return text == null ? "" : text;
	}

	static function rows(sizes:Map<String, Int>):Array<String> {
		return [for (name => size in sizes) if (size > 0) '$name: $size'];
	}

	static function word(value:Null<String>):String {
		return switch value {
			case null: "none";
			case "a": "first";
			case _: "other";
		}
	}

	static function found(id:Int):Null<{final title:String;}> {
		final post = Posts.find(Post, id);
		if (post == null) {
			return null;
		}
		return {title: post.title};
	}

	static function note(form:Form, ?format:String):String {
		if (form.note != null) {
			return form.note;
		}
		return form.title + (format ?? "");
	}

	static function when(form:Form):Null<PostDate> {
		return form.when == null ? null : PostDate.site(form.when);
	}

	static function joined(first:Null<String>, second:Null<String>):String {
		if (first == null || second == null) return "";
		return '$first$second';
	}

	static function there(posts:Array<Null<Post>>):Array<Post> {
		return [for (post in posts) if (post != null) post];
	}

	static function each(names:Array<String>):Void {
		while (names.length > 0) {
			final name = names.pop();
			if (name == null) break;
			saved(name.length);
		}
	}

	@:nullSafety(Off) static function label(status:PostStatus):String {
		return labels[status];
	}

	static function greeting(name:Null<String>, ?count:Int):String {
		var text = "Hello " + (name ?? "");
		if (count != null) text += count;
		return name == null ? text : '$text, $name.';
	}

	function lastShown():Void -> String {
		final shown = last;
		return shown == null ? () -> name : () -> name + shown;
	}

	@:nullSafety(Off) static function unchecked(name:Null<String>):String {
		return "Hello " + name;
	}

	static function logged(count:Null<Int>):String {
		return Fine.log(count) + Fine.log(null);
	}

	static inline function log(value:Null<Int>):String {
		return "count: " + Std.string(value);
	}

	static function listed(form:{final ?names:Array<String>;}):Array<Int> {
		if (form.names != null) return form.names.map(name -> name.length);
		final long = (form.names ?? []).filter(name -> name.length > 3);
		final names = form.names;
		return names == null ? [] : names.map(name -> name.length);
	}

	/** Loops over a field after each form of a test, and an inline helper that tests its argument. */
	static function looped(form:{final ?names:Array<String>;}, post:Null<Post>):Int {
		var total = 0;
		if (form.names != null) for (name in form.names) total += name.length;
		if (form.names != null && form.names.length > 0) for (name in form.names) total += name.length;
		final sizes = form.names == null ? [] : [for (name in form.names) name.length];
		if (form.names == null) return sizes.length;
		for (name in form.names) total += name.length;
		return total + titleOf(post).length;
	}

	function own():Void {
		if (list != null) for (name in list) add(name, 1);
		if (list != null) add(list.map(name -> name + "!").join(""), 1);
	}

	static inline function titleOf(post:Null<Post>):String {
		final none = "";
		return post == null ? none : post.title;
	}

	/** `cast` turns the check off for one value, also beside code that is copied. */
	static function forced(form:Form, names:{final ?all:Array<String>;}):String {
		final note:String = cast form.note;
		if (form.when != null) return "On " + form.when + (cast form.note : String);
		return names.all == null ? note : names.all.map(name -> name + note).join("");
	}

	static function forcedText(form:Form):String {
		final note:String = cast form.note;
		return form.when == null ? note : "On " + form.when;
	}

	static function buffered(name:Null<String>):String {
		final buffer = new StringBuf();
		buffer.add(name);
		return buffer.toString();
	}
}

@:nullSafety(Off) abstract Unchecked(String) from String {
	public function with(name:Null<String>):String {
		return this + name;
	}
}
"""
# Props constructed in ordinary Haxe and markup passed to helpers, including later rest arguments.
MAPPED_BUTTON_PROPS = """package recipe.cards.editor;

final class ButtonView {
	static function show(props:ButtonProps, ?extra:Bool):BrowserNode {
		return <Button {...props}/>;
	}

	public static function edit(maybe:Null<Bool>):BrowserNode {
		final local:ButtonProps = {disabled: maybe};
		final first = show({disabled: maybe});
		final group = buttons({disabled: maybe}, false, {disabled: maybe}, {disabled: maybe});
		final nested = stack(show({}), buttons({}, false, {}, {disabled: maybe}));
		return <div>{first}{group}{nested}<Button {...local}/></div>;
	}

	static inline final NONE:Null<Bool> = null;

	static function markup(maybe:Null<Bool>, change:Null<Bool->Void>):BrowserNode {
		final named = stack(<span/>, <Button disabled={maybe}/>);
		final spread = stack(<span/>, <Button {...{disabled: maybe}}/>);
		final constant = stack(<span/>, stack(<span/>, <Button disabled={NONE}/>));
		final handler = stack(<span/>, <ToggleControl label="Show" onChange={change}/>);
		return <div>{named}{spread}{constant}{handler}</div>;
	}

	static function buttons(first:ButtonProps, ?compact:Bool, ...rest:ButtonProps):BrowserNode {
		if (rest.length < 2) return show(first);
		return <div>{show(first)}{show(rest[0])}{show(rest[1])}</div>;
	}

	static function stack(...nodes:BrowserNode):BrowserNode {
		return <div>{nodes[0]}{nodes[1]}</div>;
	}

	static function count(...items:{final ?disabled:Bool;}):Int {
		return items.length;
	}

	static function valid(maybe:Null<Bool>):BrowserNode {
		final note:NoticeProps = {children: "Saved", spokenMessage: null};
		final optional:{final ?disabled:Bool;} = {disabled: maybe};
		final total = count(optional, {disabled: maybe});
		if (maybe == null) return buttons({});
		final guarded = stack(show({}), buttons({}, null, {}, {disabled: maybe}));
		final checked = stack(<span/>, <Button disabled={maybe}/>, <Button {...{disabled: maybe}}/>);
		final local:ButtonProps = {disabled: maybe, ref: null};
		return <div>{show(local)}{show({disabled: maybe})}{show({disabled: false})}{show({disabled: true})}</div>;
	}

	@:nullSafety(Off)
	static function unchecked(maybe:Null<Bool>):BrowserNode {
		return stack(show({disabled: maybe}), <Button disabled={maybe}/>);
	}
}
"""

# The same mistakes in the editor package, which the editor compile (Genes) types: a value in a function, a component that
# returns nothing, props, texts and a test that comes too late.
EDITOR_NULLS = """package recipe.cards.editor;

import recipe.cards.Labels;
import wordpress.hx.gutenberg.react.Hooks;
import wordpress.hx.gutenberg.react.ReactTypes;

final class EditorNulls {
	public static function edit(props:EditProps<Dish>):BrowserNode {
		final title = props.className;
		final pressed = useState((null : Null<Int>));
		return <div {...BlockProps.edit({})}>
			<p>{"Hello " + title}</p>
			<p>{'Hello $title'}</p>
			<p>{title.length}</p>
			<Button className={title} onClick={_ -> pressed.set(3)}>{Labels.short("a")}</Button>
			<EditorNulls.Note text={title} />
			<PlainText onChange={next -> EditAttributes.set(props, {dish: next})} value={first(title)}/>
		</div>;
	}

	/** Lists that have not loaded, and a state that takes no null. */
	static function Listed(props:{final ?items:Array<String>; final ?active:Bool; final ?first:String;}):ReactNode {
		final posts = useState((null : Null<Array<String>>));
		final text = useState("a");
		final local = props.items;
		final lengths = props.items.map(item -> item.length);
		final long = posts.value.filter(item -> item.length > 3);
		final same = local.map(item -> item);
		text.set(props.items == null ? null : "b");
		text.set(maybe(3));
		final named = props.first;
		text.set(named);
		return <ul>
			<for {post in posts.value}><li key={post}>{post}</li></for>
			<for {item in props.items}><li key={item}>{item}</li></for>
			<for {item in local}><li key={item}>{item}</li></for>
			<if {props.active}><li>active</li></if>
		</ul>;
	}

	static function cleared(items:Null<Array<String>>):Array<Int> {
		if (items == null) return [];
		return items.map(item -> {
			items = null;
			return item.length;
		});
	}

	static function maybe(id:Int):Null<String> {
		return id == 3 ? null : "a";
	}

	static function first(names:String):String {
		return names;
	}

	static function Note(props:{final text:String;}):BrowserNode {
		if (props.text == "") {
			return null;
		}
		return <p>{props.text}</p>;
	}

	@:nullSafety(Off) static function unchecked(title:Null<String>):String {
		return title + first(title);
	}
}
"""

# A module outside the editor package whose browser code no server compile types.
EDITOR_NULLS_HELPER = """package recipe.cards;

final class Labels {
	static final short_:Map<String, String> = ["a" => "A"];

	public static function short(name:String):String {
		#if js
		return short_[name];
		#else
		return name;
		#end
	}
}
"""

# The attributes of the two views, a class of the test's own.
EDITOR_NULLS_ATTRIBUTES = """package recipe.cards;

@:structInit final class Dish {
	public final dish = "Untitled dish";
	public final minutes = 30;
	public final vegetarian = false;
}
"""

# Ordinary editor code with values that can be null, which must give no error.
EDITOR_NULLS_HANDLED = """package recipe.cards.editor;

import wordpress.hx.gutenberg.components.ButtonProps.ButtonVariant;
import wordpress.hx.gutenberg.editor.CurrentPost;
import wordpress.hx.gutenberg.editor.EntityProp;
import wordpress.hx.gutenberg.editor.PostTypeName;
import wordpress.hx.gutenberg.react.DomTypes;
import wordpress.hx.gutenberg.react.Hooks;
import wordpress.hx.gutenberg.react.ReactTypes;

typedef BadgeProps = {
	final label:String;
	final ?hint:String;
	@:optional final note:String;
	@:optional final onPick:String->Void;
}

typedef MoreProps = {
	final ?title:String;
	final items:Array<String>;
	final post:Null<{final id:Int; final ?slug:String;}>;
}

final class EditorFine {
	static var timer:Null<Int> = null;
	static final names:Map<String, String> = ["a" => "A"];

	public static function edit(props:EditProps<Dish>):BrowserNode {
		final attributes = props.attributes;
		return <div {...BlockProps.edit({className: props.className})}>
			<PlainText onChange={next -> EditAttributes.set(props, {dish: next, minutes: attributes.minutes + 1})} value={attributes.dish}/>
			<Button onClick={_ -> EditAttributes.set(props, saved -> saved.vegetarian, !attributes.vegetarian)}>{attributes.dish}</Button>
			<EditorFine.Panel/>
		</div>;
	}

	/** State and refs that start as null, optional children and props, a test in <if>, and a list. */
	static function Panel():ReactNode {
		final chosen = useState((null : Null<String>));
		final open = useState(false);
		final box = useRef((null : Null<HtmlButtonElement>));
		final value = chosen.value;
		useEffect(() -> {
			final button = box.current;
			if (button != null) button.focus();
		}, []);
		return <section>
			{value}
			<p>{value}</p>
			<p>{value == null ? "none" : value}</p>
			{open.value ? "yes" : null}
			<if {value != null}><p id={value}>{value}</p></if>
			<if {value != null && value.length > 3}>{value.toUpperCase()}</if>
			<if {open.value}><p>open</p><else><p>closed</p></if>
			<for {name in ["a", "b"]}><li key={name}>{names[name]}</li></for>
			<EditorFine.Badge label="x" note={value} hint={value}/>
			<EditorFine.Badge label={value ?? ""} onPick={next -> chosen.set(next)}/>
			<Button ref={box} className={value ?? ""} variant={ButtonVariant.Primary} onClick={_ -> chosen.set(null)}>Clear</Button>
			<TextControl __next40pxDefaultSize help={value} label="Name" onChange={next -> chosen.set(next)} value={value ?? ""}/>
		</section>;
	}

	static function Badge(props:BadgeProps):BrowserNode {
		final note = props.note;
		return <Button
			className={props.hint ?? ""}
			onClick={_ -> {
				final pick = props.onPick;
				if (pick != null) pick(props.label);
			}}
		>{props.label}{props.note}{note == null ? "" : note}</Button>;
	}

	/** A state that takes null, set to values that can be null, and read after a test of `state.value` itself. */
	static function States(props:{final ?items:Array<String>; final ?active:Bool; final flag:Bool; final next:String;}):ReactNode {
		final num = useState((null : Null<Int>));
		final text = useState((null : Null<String>));
		final post = useState((null : Null<{final name:String;}>));
		final posts = useState((null : Null<Array<{final name:String;}>>));
		final found = find(3);
		num.set(found);
		num.set(find(3));
		num.set(props.flag ? 1 : null);
		text.set(props.next == "" ? null : props.next);
		if (post.value != null) text.set(post.value.name);
		final names = posts.value == null ? [] : posts.value.map(one -> one.name);
		final local = props.items;
		if (local != null) names.push(local.map(item -> item + "!").join(", "));
		final long = (props.items ?? []).filter(item -> item.length > 3);
		return <ul>
			<if {post.value != null}><li>{post.value.name}</li></if>
			<if {props.active == true}><li>{names[0]}{long[0]}</li></if>
			<for {one in posts.value ?? []}><li key={one.name}>{one.name}</li></for>
			<if {props.items != null}><for {item in props.items}><li key={item}>{item}</li></for></if>
		</ul>;
	}

	/** Loops over a field after each form of a test, and an inline helper that tests its argument. */
	static function looped(props:{final ?items:Array<String>;}, post:Null<{final name:String;}>):Int {
		var total = 0;
		if (props.items != null) for (item in props.items) total += item.length;
		if (props.items != null && props.items.length > 0) for (item in props.items) total += item.length;
		final sizes = props.items == null ? [] : [for (item in props.items) item.length];
		if (props.items == null) return sizes.length;
		for (item in props.items) total += item.length;
		return total + nameOf(post).length;
	}

	static inline function nameOf(post:Null<{final name:String;}>):String {
		final none = "";
		return post == null ? none : post.name;
	}

	static function forced(props:{final ?items:Array<String>; final ?note:String;}):String {
		final note:String = cast props.note;
		return props.items == null ? note : props.items.map(item -> item + note).join("");
	}

	static function find(id:Int):Null<Int> {
		return id == 3 ? null : id;
	}

	/** Entity data, asynchronous code, an early return of nothing, and texts. */
	static function More(props:MoreProps):ReactNode {
		final rows = useState(([] : Array<String>));
		final title:Null<String> = EntityProp.ofPost(PostTypeName.literal("post"), "title").first;
		final type = CurrentPost.typeName();
		useEffect(() -> {
			timer = js.Browser.window.setTimeout(() -> timer = null, 10);
			load().then(text -> rows.set([text]));
		}, []);
		final post = props.post;
		if (post == null) return null;
		final slug = post.slug;
		var label = "";
		if (title != null) label += title;
		label += props.items.length;
		final line = 'Post ${post.id} ' + (slug == null ? "" : slug) + (type ?? "none");
		return <div {...BlockProps.edit({className: props.title})}>
			{line}{label}{props.items[0]}{post.slug}{maybe(title)}
			<h2>{tr('Items of $label')}</h2>
			<Notice onRemove={() -> rows.set([])}>{'${rows.value.length} rows'}</Notice>
		</div>;
	}

	static function maybe(title:Null<String>):Null<BrowserNode> {
		return title == null ? null : <p>{title}</p>;
	}

	static function load():js.lib.Promise<String> {
		return js.Browser.window.fetch("/x").then(answer -> answer.text());
	}
}
"""
# Two classes of the markup package. The check of nulls in texts copies an initial value, and a copy is no code outside that package.
NULLS_MARKUP = {
    "src/pos/check/markup/Words.hx": "package pos.check.markup;\n\nfinal class Words {\n\tpublic static final word:Null<String> = null;\n}\n",
    "src/pos/check/markup/Title.hx": "package pos.check.markup;\n\nfinal class Title {\n"
    '\tpublic static final text = "On " + (Words.word ?? "");\n}\n',
}
ITEM_ERROR = "Cannot perform array access on nullable value."
LIST_FORM = (
    "This text or list can be null; for a list, a loop, `map` and `filter` also read its `length` and its items. Test it first, such as "
    "`if (value == null) return ...;`, or say what to use then: `value?.length ?? 0`, or an empty list, such as `(items ?? []).map(...)` "
    "or `<for {item in items ?? []}>`."
)
PARSE_ERROR = SITE_HEADER + (
    "\tpublic static final definition = WordPress.plugin();\n"
    "\n"
    "\tstatic function broken():Void {\n"
    "\t\tvar count = ;\n"
    "\t}\n"
    "}\n"
)
WARNING_THEN_ERROR = SITE_HEADER + (
    "\tpublic static final definition = WordPress.plugin();\n"
    "\n"
    "\tstatic function use():Void {\n"
    "\t\tChecks.check(42);\n"
    "\t}\n"
    "}\n"
)
CHECKS_MACRO = (
    "package pos.check;\n"
    "\n"
    "import haxe.macro.Context;\n"
    "import haxe.macro.Expr;\n"
    "\n"
    "final class Checks {\n"
    "\tpublic static macro function check(value:Expr):Expr {\n"
    '\t\tContext.warning("the value is checked\\nat compile time", value.pos);\n'
    '\t\tContext.error("check refuses every value", Context.currentPos());\n'
    "\t\treturn macro null;\n"
    "\t}\n"
    "}\n"
)
STD_OVERRIDE = SITE_HEADER + (
    "\tpublic static final definition = WordPress.plugin();\n"
    "}\n"
    "\n"
    "class Names extends haxe.ds.StringMap<Int> {\n"
    "\toverride public function get(key:String):Null<String> {\n"
    "\t\treturn null;\n"
    "\t}\n"
    "}\n"
)
MACRO_EXCEPTION = SITE_HEADER + (
    "\tpublic static final definition = WordPress.plugin();\n"
    "\n"
    "\tstatic function use():Void {\n"
    "\t\tBoom.go();\n"
    "\t}\n"
    "}\n"
)
# A macro whose exception quotes two absolute paths, Haxe's StdTypes.hx and a project file, and three REST routes
# that name no file and must stay as they are (on macOS, /users exists, so /users/me has an existing parent).
BOOM_MACRO = (
    "package pos.check;\n"
    "\n"
    "import haxe.macro.Context;\n"
    "import haxe.macro.Expr;\n"
    "\n"
    "final class Boom {\n"
    "\tpublic static macro function go():Expr {\n"
    '\t\tfinal std = sys.FileSystem.fullPath(Context.resolvePath("StdTypes.hx"));\n'
    '\t\tfinal site = sys.FileSystem.fullPath("src/pos/check/Site.hx");\n'
    '\t\tthrow new haxe.Exception("macro failed reading " + std + " and " + site + "; the routes /wp-json/acme/v1, /users/me and /dev/v1 stay");\n'
    "\t}\n"
    "}\n"
)
PHP_ONLY_ERROR = SITE_HEADER + (
    "\tpublic static final definition = WordPress.plugin({hooks: [Hook.action(Hooks.init, Site.start)]});\n"
    "\n"
    "\tpublic static function start():Void {\n"
    "\t\t#if php\n"
    '\t\tfinal count:Int = "three";\n'
    "\t\t#end\n"
    "\t}\n"
    "}\n"
)
# Haxe 4.3.7 crashes at a `throw` that is a value in an object with another value after it, and gives no position.
CRASH = PHP_ONLY_ERROR.replace(
    '\t\t#if php\n\t\tfinal count:Int = "three";\n\t\t#end\n',
    '\t\ttrace({minutes: (throw "later" : Int), servings: 2});\n',
)
PRIVATE_FIXES = [
    "  fix: Keep each hook callback and route handler a public static Haxe method with the documented types, then rebuild.",
    "  fix: If the bounded stock closure changed, migrate the behavior to the native compiler instead of weakening isolation.",
]
# The editor and markup cases add a module the test owns to a copy of Recipe
# Cards, so that edits to the example's own files cannot move the expected
# positions.
EDITOR_PROBE = (
    "package recipe.cards.editor;\n"
    "\n"
    "/** Written by test-diagnostic-positions.py: an error that only the editor compile (Genes) types. */\n"
    "final class PositionProbe {\n"
    "\tpublic static function minutes():String {\n"
    "\t\tfinal minutes:String = 25;\n"
    "\t\treturn minutes;\n"
    "\t}\n"
    "}\n"
)
# An override in the editor package of a method of tink_core 2.1.1, the version
# that packages/gutenberg/haxe_libraries/tink_core.hxml pins.
LIBRARY_PROBE = (
    "package recipe.cards.editor;\n"
    "\n"
    "/** Written by test-diagnostic-positions.py: an override whose base field is in a Haxe library. */\n"
    "class PositionProbe extends tink.core.Error.TypedError<Int> {\n"
    "\toverride public function toString():Int {\n"
    "\t\treturn 1;\n"
    "\t}\n"
    "}\n"
)
MARKUP_PROBE = (
    "package recipe.cards.markup;\n"
    "\n"
    "/** Written by test-diagnostic-positions.py: code in the markup package that reflaxe.php refuses. */\n"
    "final class PositionProbe {\n"
    "\tpublic static function loud(dish:String):String {\n"
    "\t\treturn dish + dish.lastIndexOf('!');\n"
    "\t}\n"
    "}\n"
)


def line_matches(line: str, expected: str | re.Pattern[str], root: Path) -> bool:
    """An exact line, or a pattern whose named groups are absolute paths: `std` Haxe's standard library (it holds
    StdTypes.hx), `library` a Haxe library (it holds haxelib.json), `project` the project of the case."""
    if isinstance(expected, str):
        return line == expected
    match = expected.fullmatch(line)
    if match is None:
        return False
    groups = match.groupdict()
    return (
        ("std" not in groups or (Path(groups["std"]) / "StdTypes.hx").is_file())
        and ("library" not in groups or (Path(groups["library"]) / "haxelib.json").is_file())
        and ("project" not in groups or Path(groups["project"]) == root)
    )


def load_contract():
    spec = importlib.util.spec_from_file_location("project_cli_contract", REPOSITORY / "scripts/project-cli/test-contract.py")
    if spec is None or spec.loader is None:
        raise SystemExit("cannot load scripts/project-cli/test-contract.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def check_parser() -> None:
    printed = subprocess.run(
        [
            "haxe",
            "-cp",
            str(PACKAGE / "src"),
            "-cp",
            str(PACKAGE / "test/haxe-report/src"),
            "-main",
            "haxereport.PrintReports",
            "--interp",
        ],
        text=True,
        capture_output=True,
        check=False,
    )
    expected = (PACKAGE / "test/haxe-report/expected/reports.txt").read_text(encoding="utf-8")
    if printed.returncode != 0 or printed.stdout != expected:
        raise SystemExit(f"HaxeReport read the hand-written output differently:\n{printed.stdout}{printed.stderr}")
    print("✓ parser: hand-written Haxe output")


class Checks:
    def __init__(self, executable: list[str], scratch: Path) -> None:
        self.executable = executable
        self.contract = load_contract()
        schema = json.loads((REPOSITORY / "schemas/cli-event.schema.json").read_text())
        self.validator = self.contract.ClosedSchemaValidator(schema)
        self.failures: list[str] = []
        created = subprocess.run(
            executable + ["new", "plugin", "pos-check", "--project", str(scratch)],
            text=True,
            capture_output=True,
            check=False,
        )
        if created.returncode != 0:
            raise SystemExit("wphx new plugin failed:\n" + created.stdout + created.stderr)
        self.plugin = scratch / "pos-check"
        self.example = scratch / "example"
        # Folders of this machine that no JSON event may name.
        self.machine_roots = (str(Path.home()), str(scratch))
        tracked = subprocess.run(
            ["git", "-C", str(REPOSITORY), "ls-files", "-z", "--", "examples/first-vertical"],
            capture_output=True,
            check=True,
        ).stdout.decode().split("\0")
        for relative in filter(None, tracked):
            target = self.example / Path(relative).relative_to("examples/first-vertical")
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(REPOSITORY / relative, target)

    def check(self, root: Path) -> tuple[subprocess.CompletedProcess[str], subprocess.CompletedProcess[str]]:
        runs = []
        for flags in (["--json"], []):
            runs.append(
                subprocess.run(
                    self.executable + ["check"] + flags,
                    cwd=root,
                    text=True,
                    capture_output=True,
                    check=False,
                    timeout=600,
                )
            )
        return runs[0], runs[1]

    def case(
        self,
        name: str,
        root: Path,
        relative: str,
        source: str,
        expected_source: dict[str, object] | None,
        expected_stderr: list[str | re.Pattern[str]],
        *,
        expected_notes: list[dict[str, object]] | None = None,
        expected_remediations: list[str] | None = None,
        expected_fields: dict[str, object] | None = None,
        extra_files: dict[str, str] | None = None,
        code: str = "WPHX2002",
        stage: str = STAGE,
    ) -> None:
        """`expected_stderr` lines are exact text, or a pattern for a line that holds a machine's absolute paths (line_matches)."""
        written = {root / relative: source} | {root / name_: text for name_, text in (extra_files or {}).items()}
        originals = {path: path.read_text(encoding="utf-8") if path.exists() else None for path in written}
        for path, text in written.items():
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(text, encoding="utf-8")
        try:
            json_run, human_run = self.check(root)
        finally:
            for path, text in originals.items():
                if text is None:
                    path.unlink()
                else:
                    path.write_text(text, encoding="utf-8")
        problems: list[str] = []
        events = [json.loads(line) for line in json_run.stdout.splitlines() if line.startswith("{")]
        diagnostics = [event for event in events if event.get("event") == "diagnostic"]
        if json_run.returncode != 5:
            problems.append(f"wphx check --json exited {json_run.returncode}, expected 5")
        # Every event of the run: the closed schema, no machine path, the path rules of each source, the run's order.
        try:
            self.contract.validate_cli_run(events, self.validator, exit_code=json_run.returncode, machine_roots=self.machine_roots)
        except self.contract.ContractError as error:
            problems.append(f"the events fail the event contract: {error}")
        if len(diagnostics) != 1:
            problems.append(f"expected one diagnostic event, found {len(diagnostics)}")
        else:
            event = diagnostics[0]
            diagnostic = event["payload"]["diagnostic"]
            if event["stage"] != stage or diagnostic["code"] != code:
                problems.append(f"diagnostic is {diagnostic['code']} at {event['stage']}, expected {code} at {stage}")
            if diagnostic.get("source") != expected_source:
                problems.append(f"source is {diagnostic.get('source')!r}, expected {expected_source!r}")
            if expected_notes is not None and diagnostic.get("notes") != expected_notes:
                problems.append(f"notes are {diagnostic.get('notes')!r}, expected {expected_notes!r}")
            if expected_remediations is not None and diagnostic.get("remediations") != expected_remediations:
                problems.append(f"remediations are {diagnostic.get('remediations')!r}, expected {expected_remediations!r}")
            for field, value in (expected_fields or {}).items():
                if diagnostic.get(field) != value:
                    problems.append(f"{field} is {diagnostic.get(field)!r}, expected {value!r}")
        if human_run.returncode != 5:
            problems.append(f"wphx check exited {human_run.returncode}, expected 5")
        lines = human_run.stderr.splitlines()
        if len(lines) != len(expected_stderr) or not all(
            line_matches(line, expected, root) for line, expected in zip(lines, expected_stderr)
        ):
            problems.append(f"terminal output is {lines!r}, expected {expected_stderr!r}")
        if problems:
            self.failures.append(name + ": " + "; ".join(problems))
            print(f"✗ {name}")
        else:
            print(f"✓ {name}")

    def run(self) -> None:
        site = "src/pos/check/Site.hx"
        # Line 12 is "\t\t\tcase Refused | Failed: false;". Haxe's own error does not say how a refusal is written now.
        new_form = "Write `Refused(_)` instead of `Refused`, such as `case Refused(_):`, or `Refused(reason)` to read why the write was refused."
        self.case(
            "a refusal without its reason",
            self.plugin,
            site,
            OLD_REFUSAL,
            {"path": site, "origin": "project", "line": 13, "column": 9, "endLine": 13, "endColumn": 16},
            [
                f"{site}:13:9: wphx WPHX2002 [{STAGE}]: (reason : wordpresshx.api.PostRefusal) -> wordpresshx.api.PostRemoval should be "
                "wordpresshx.api.PostRemoval",
                f"{site}:11:17: Invalid match: Not enough patterns",
                "  fix: " + new_form,
            ],
            expected_remediations=[new_form],
        )
        # The same for "\t\t\tcase Refused(_) | Failed: false;", and for "Failed(null)" of a create, which Haxe reports without a type.
        old_failures = (
            ("a failure without its cause", OLD_FAILURE, 28, "(failure : wordpresshx.api.PostFailure) -> wordpresshx.api.PostUpdate<wordpresshx.api.Post> should be "
             "wordpresshx.api.PostUpdate<wordpresshx.api.Post>", "Write `Failed(_)` instead of `Failed`, such as `case Failed(_):`, or `Failed(failure)` to read "
             "`failure.code`; after `Posts.create`, `Failed(post, failure)`."),
            ("a new post in part, without the cause", OLD_CREATE, 34, "Not enough arguments", "Fix the reported Haxe source error and rerun the command. After "
             "`Posts.create`, `Failed` has two values: write `Failed(post, _)` instead of `Failed(post)`, or `Failed(_)`."),
        )
        for name, source, end, message, form in old_failures:
            unmatched = [] if source is OLD_CREATE else [f"{site}:11:17: Invalid match: Not enough patterns"]
            self.case(
                name,
                self.plugin,
                site,
                source,
                {"path": site, "origin": "project", "line": 13, "column": 22, "endLine": 13, "endColumn": end},
                [f"{site}:13:22: wphx WPHX2002 [{STAGE}]: {message}", *unmatched, "  fix: " + form],
                expected_remediations=[form],
            )
        # A post's date was a text, `dateGmt`, and `Posts.list` took the place of `Posts.query`: `wphx` shows the form of now.
        date_forms = (
            (
                "the date by its old name",
                "Posts.find(Post, id).dateGmt",
                (31, 38),
                "Null<wordpresshx.api.Post> has no field dateGmt",
                "Read `date` instead of `dateGmt`: `post.date.formatDate()` shows it, `post.date.siteText()` and `post.date.gmtText()` are texts "
                "of it, and `date: post.date` in a write leaves it as it is.",
            ),
            (
                "a date in place of a text",
                "Posts.find(Post, id).date",
                (3, 35),
                "wordpresshx.api.PostDate should be String",
                "A `PostDate` is not a text: write it as it is, such as `date: post.date`, or take a text of it with `formatDate()`, `siteText()` "
                "or `gmtText()`.",
            ),
            (
                "a date inside a text",
                "'On ${Posts.find(Post, id).date}'",
                (3, 43),
                "wordpresshx.api._PostDate.PostDateInText should be String",
                "Say how the text shows the date: `formatDate()` and `formatTime()` for a visitor, or `gmtText()`, such as "
                "`'On ${post.date.formatDate()}'`.",
            ),
        )
        for name, read, (start, end), message, form in date_forms:
            self.case(
                name,
                self.plugin,
                site,
                DATE_TEXT.replace("READ", read),
                {"path": site, "origin": "project", "line": 11, "column": start, "endLine": 11, "endColumn": end},
                [f"{site}:11:{start}: wphx WPHX2002 [{STAGE}]: {message}", "  fix: " + form],
                expected_remediations=[form],
            )
        # Haxe takes a value that can be null where the type has none; the typing compile does not (`requireNullSafety`). A null in
        # a loader's record would print an empty block, and one in a route's answer a 500. One compile of a module with a null of
        # each kind, each with its own fix, beside one with the forms that the README gives, which has no error.
        nulls = "src/pos/check/Nulls.hx"
        content = "content : wordpresshx.api.RenderedContent"
        maybe = "content : Null<wordpresshx.api.RenderedContent>"
        found = (
            ("8:2", 'Field "counter" is not nullable thus should have an initial value.',
             "Give the field a value where it is declared, such as `static var counter = 0;`, or make its type `Null<...>`."),
            ("13:3", "Cannot call method show until all instance fields are initialized.",
             "Set every field in the constructor first, and call methods or pass `this` on after that."),
            ("20:10", 'Cannot access "title" of a nullable value.',
             "The value before the dot can be null, as `Posts.find` gives for a post that is not there. Test it first, such as "
             "`if (value == null) return ...;`, or say what to use then: `value?.field ?? other`."),
            ("24:3", "Cannot return nullable value of Null<String> as String",
             "This value can be null. Test it first, such as `if (value == null) return ...;`, or say what to use then: `value ?? other`."),
            ("28:3", f"Cannot return nullable value of {{ id : Int, {maybe} }} as {{ id : Int, {content} }}",
             "`Posts.renderedContent` is null for a post that this visitor may not see, such as one with a password. Write "
             "`Posts.renderedContent(post) ?? Posts.noContent()` to show the post without its content, or leave the post out."),
            ("32:3", f"Cannot return nullable value of {{ day : Null<String>, {maybe} }} as {{ day : String, {maybe} }}",
             "Haxe marks the whole record, but only `day` can be null: say what to use then, such as `day: value ?? other`, or test the value first."),
            ("37:10", "Cannot concatenate two nullable values.",
             "Both values can be null. When a test before this line leaves out both, Haxe does not follow it here: write a text with the "
             "two in it, such as `'$first$second'`. Otherwise say what to use for each: `(first ?? \"\") + (second ?? \"\")`."),
            ("41", "Cannot return nullable value of String as String",
             "A part of this value can be null. After `case null` in a `switch`, Haxe does not know that the other cases have a value: test "
             "with `if (value == null) return ...;` before it. For `map[key]`, say what to use then: `map[key] ?? other`."),
            # A loop over a list that nobody tested has Haxe's two errors, with one fix.
            ("65:3", ITEM_ERROR, LIST_FORM),
            ("65:3", 'Cannot access "length" of a nullable value.', LIST_FORM),
            *((at, 'Cannot pass nullable value to not-nullable argument "value" of function "addToText".',
               "This value can be null, and the text would then hold the word `null`. Say what to write then, such as "
               "`\"On \" + (value ?? \"\")` or `'On ${value ?? \"\"}'`, or test it first, such as `if (value == null) return ...;`.")
              for at in ("48:25", "49:11", "50:23", "54:10", "54:17")),
            # `map` and `filter` of a list, whose code Haxe inlines on the server too: one error each, at the list.
            ("60:15", "Cannot assign nullable value here.",
             "This value can be null. Test it first, such as `if (value == null) return ...;`, or say what to use then: `value ?? other`."),
            *((at, 'Cannot access "length" of a nullable value.', LIST_FORM) for at in ("61:10", "59:16")),
        )  # fmt: skip
        # A fix that several errors share is shown once.
        forms = list(dict.fromkeys(form for _at, _message, form in found))
        self.case(
            "values that can be null",
            self.plugin,
            nulls,
            NULLS,
            {"path": nulls, "origin": "project", "line": 8, "column": 2, "endLine": 8, "endColumn": 25},
            [
                f"{nulls}:{at}: " + (f"wphx WPHX2002 [{STAGE}]: " if index == 0 else "") + "Null safety: " + message
                for index, (at, message, _form) in enumerate(found)
            ] + ["  fix: " + form for form in forms],
            expected_remediations=forms,
            extra_files={"src/pos/check/Fine.hx": NULLS_HANDLED} | NULLS_MARKUP,
        )
        # An author that can be null would be no filter, so the fix names the option instead of only the null.
        read_id_form = (
            "This ID can be null, and `Posts.list` would then not know whose posts to give. Test it first, such as "
            "`if (id == null) return [];`, or leave out the option for the posts of all."
        )
        self.case(
            "a list by an author that can be null",
            self.plugin,
            site,
            DATE_TEXT.replace("READ", '"" + Posts.list(Post, {author: Posts.find(Post, id)?.authorId}).length'),
            {"path": site, "origin": "project", "line": 11, "column": 41, "endLine": 11, "endColumn": 71},
            [
                f"{site}:11:41: wphx WPHX2002 [{STAGE}]: Null safety: Cannot pass nullable value to not-nullable argument \"id\" of function "
                '"givenId".',
                "  fix: " + read_id_form,
            ],
            expected_remediations=[read_id_form],
        )
        read_ids_form = (
            "This list of IDs can be null. Test it first, such as `if (ids == null) return [];`, or say what to use then: "
            "`exclude: ids ?? []` leaves no post out, and `ids: ids ?? []` finds none."
        )
        self.case(
            "a list of IDs that can be null",
            self.plugin,
            site,
            DATE_TEXT.replace("READ", '"" + Posts.list(Post, {exclude: id > 0 ? [id] : null}).length'),
            {"path": site, "origin": "project", "line": 11, "column": 42, "endLine": 11, "endColumn": 62},
            [
                f"{site}:11:42: wphx WPHX2002 [{STAGE}]: Null safety: Cannot pass nullable value to not-nullable argument \"ids\" of function "
                '"givenIds".',
                "  fix: " + read_ids_form,
            ],
            expected_remediations=[read_ids_form],
        )
        # `Posts.list` counts nothing, so a use of its total does not compile; line 11 is "\t\treturn Posts.list(Post).total;".
        list_form = (
            "An array of posts, as `Posts.list` gives it, holds the posts themselves: remove `.posts`. `Posts.listWithTotal` counts all "
            "the posts that match and has `posts`, `total` and `pages`; it lists what the current user may read, so it is no replacement "
            "for `Posts.listWithoutPermissionCheck`, which has no total."
        )
        self.case(
            "the total of a list that does not count",
            self.plugin,
            site,
            DATE_TEXT.replace("READ", "Posts.list(Post).total"),
            {"path": site, "origin": "project", "line": 11, "column": 27, "endLine": 11, "endColumn": 32},
            [f"{site}:11:27: wphx WPHX2002 [{STAGE}]: Array<wordpresshx.api.Post> has no field total", "  fix: " + list_form],
            expected_remediations=[list_form],
        )
        # Line 5 is "import wordpresshx.api.PostQuery;", a type that is gone with `Posts.query`.
        query_form = "Remove `PostQuery`: `Posts.list(Post, {status: Draft, perPage: 5})` takes the options that `Posts.query` took."
        self.case(
            "an import of the older query",
            self.plugin,
            site,
            OLD_REFUSAL.replace("import wordpresshx.api.Posts;", "import wordpresshx.api.PostQuery;"),
            {"path": site, "origin": "project", "line": 5, "column": 8, "endLine": 5, "endColumn": 33},
            [f"{site}:5:8: wphx WPHX2002 [{STAGE}]: Type not found : wordpresshx.api.PostQuery", "  fix: " + query_form],
            expected_remediations=[query_form],
        )
        # Line 9 is "\t\treturn Std.parseInt(42);": 42 takes columns 23 and 24.
        self.case(
            "a type error in a project file",
            self.plugin,
            site,
            TYPE_ERROR,
            {"path": site, "origin": "project", "line": 9, "column": 23, "endLine": 9, "endColumn": 25},
            [
                f"{site}:9:23: wphx WPHX2002 [{STAGE}]: Int should be String",
                "  ... For function argument 'x'",
                FIX,
            ],
            expected_notes=[
                {
                    "message": "For function argument 'x'",
                    "source": {"path": site, "origin": "project", "line": 9, "column": 23, "endLine": 9, "endColumn": 25},
                }
            ],
        )
        # Line 6: Site.ping starts after one tab and 83 characters, at column 85. An inline callback is refused by its
        # own check (PluginErrors.CallbackModifier): its code, its problem and its fix replace WPHX2002 and the generic fix.
        ping = {"path": site, "origin": "project", "line": 6, "column": 85, "endLine": 6, "endColumn": 94}
        ping_problem = "`Hook.action` callback `pos.check.Site.ping` is `inline`, so the generated PHP cannot call it by its name."
        ping_fix = "Remove `inline` from the declaration of `pos.check.Site.ping`."
        self.case(
            "a WordPress.plugin macro error",
            self.plugin,
            site,
            MACRO_ERROR,
            ping,
            [f"{site}:6:85: wphx WPHX7028 [{STAGE}]: {ping_problem}", f"  fix: {ping_fix}"],
            code="WPHX7028",
            expected_remediations=[ping_fix],
            expected_fields={
                "problem": ping_problem,
                "reference": CHECK_REFERENCE + "wphx7028",
                "errors": [
                    {
                        "message": f"WPHX7028: {ping_problem} Fix: {ping_fix}",
                        "code": "WPHX7028",
                        "problem": ping_problem,
                        "fix": ping_fix,
                        "reference": CHECK_REFERENCE + "wphx7028",
                        "source": ping,
                    }
                ],
            },
        )
        # A check of the project API with a stable code (wordpresshx._internal.PluginErrors): the diagnostic takes
        # its code, its problem, its fix as the only remediation, and the README's entry for the code. Line 6: the
        # URI literal starts after one tab and 62 characters, at column 64, and its closing quote is column 102.
        uri = {"path": site, "origin": "project", "line": 6, "column": 64, "endLine": 6, "endColumn": 103}
        problem = "`updateUri` is `http://updates.example.com/pos-check/`, which does not start with `https://`."
        fix = "Set `updateUri` to `https://updates.example.com/pos-check/`."
        self.case(
            "a WordPress.plugin check with its own code and fix",
            self.plugin,
            site,
            CODED_ERROR,
            uri,
            [f"{site}:6:64: wphx WPHX7009 [{STAGE}]: {problem}", f"  fix: {fix}"],
            code="WPHX7009",
            expected_remediations=[fix],
            expected_fields={
                "problem": problem,
                "reference": CHECK_REFERENCE + "wphx7009",
                "errors": [
                    {
                        "message": f"WPHX7009: {problem} Fix: {fix}",
                        "code": "WPHX7009",
                        "problem": problem,
                        "fix": fix,
                        "reference": CHECK_REFERENCE + "wphx7009",
                        "source": uri,
                    }
                ],
            },
        )
        # Two errors with codes: each shows its own problem and fix under it, the second with its code, and the JSON
        # carries both. Line 9 is "\t\tTwice.refuse(1, 2);": 1 is column 16 and 2 is column 19.
        first = {"path": site, "origin": "project", "line": 9, "column": 16, "endLine": 9, "endColumn": 17}
        second = {"path": site, "origin": "project", "line": 9, "column": 19, "endLine": 9, "endColumn": 20}
        self.case(
            "two check errors, each with its own fix",
            self.plugin,
            site,
            TWO_CHECKS,
            first,
            [
                f"{site}:9:16: wphx WPHX7006 [{STAGE}]: `WordPress.plugin` sets `hooks` twice.",
                "  fix: Remove one of the two `hooks` fields.",
                f"{site}:9:19: WPHX7011: `WordPress.plugin` sets `restNamespace` but declares no routes.",
                "  fix: Remove `restNamespace`.",
            ],
            code="WPHX7006",
            expected_remediations=["Remove one of the two `hooks` fields."],
            expected_fields={
                "problem": "`WordPress.plugin` sets `hooks` twice.",
                "reference": CHECK_REFERENCE + "wphx7006",
                "errors": [
                    {
                        "message": "WPHX7006: `WordPress.plugin` sets `hooks` twice. Fix: Remove one of the two `hooks` fields.",
                        "code": "WPHX7006",
                        "problem": "`WordPress.plugin` sets `hooks` twice.",
                        "fix": "Remove one of the two `hooks` fields.",
                        "reference": CHECK_REFERENCE + "wphx7006",
                        "source": first,
                    },
                    {
                        "message": "WPHX7011: `WordPress.plugin` sets `restNamespace` but declares no routes. Fix: Remove `restNamespace`.",
                        "code": "WPHX7011",
                        "problem": "`WordPress.plugin` sets `restNamespace` but declares no routes.",
                        "fix": "Remove `restNamespace`.",
                        "reference": CHECK_REFERENCE + "wphx7011",
                        "source": second,
                    },
                ],
            },
            extra_files={"src/pos/check/Twice.hx": TWICE_MACRO},
        )
        # Line 9 is "\t\tvar count = ;": Haxe stops at the semicolon, column 15.
        self.case(
            "a parse error",
            self.plugin,
            site,
            PARSE_ERROR,
            {"path": site, "origin": "project", "line": 9, "column": 15, "endLine": 9, "endColumn": 16},
            [f"{site}:9:15: wphx WPHX2002 [{STAGE}]: Expected expression", FIX],
        )
        # Line 9 is "\t\tChecks.check(42);": the call takes columns 3 to 18, and the
        # warning before the error points at 42 (columns 16 and 17). The warning
        # and the `... ` line that continues it are not errors.
        self.case(
            "a macro's warning of two lines, then its error",
            self.plugin,
            site,
            WARNING_THEN_ERROR,
            {"path": site, "origin": "project", "line": 9, "column": 3, "endLine": 9, "endColumn": 19},
            [f"{site}:9:3: wphx WPHX2002 [{STAGE}]: check refuses every value", FIX],
            expected_notes=None,
            extra_files={"src/pos/check/Checks.hx": CHECKS_MACRO},
        )
        # Line 10 is "\toverride public function get(key:String):Null<String> {":
        # get takes columns 27 to 29. Haxe 4.3.7's std/haxe/ds/StringMap.hx has
        # "\tfunction get(key:String):Null<T>;" on line 46: get takes columns 11
        # to 13. The note keeps that position: <haxe-std> in JSON, the absolute
        # path of the standard library on the terminal.
        own = {"path": site, "origin": "project", "line": 10, "column": 27, "endLine": 10, "endColumn": 30}
        self.case(
            "an override whose note is in the standard library",
            self.plugin,
            site,
            STD_OVERRIDE,
            own,
            [
                f"{site}:10:27: wphx WPHX2002 [{STAGE}]: Field get overrides parent class with different or incomplete type",
                re.compile(r"  \.\.\. (/\S+/std)/haxe/ds/StringMap\.hx:46:11: Base field is defined here"),
                "  ... error: Null<String> should be Null<Int>",
                "  ... have: (...) -> Null<...>",
                "  ... want: (...) -> Null<...>",
                FIX,
            ],
            expected_notes=[
                {
                    "message": "Base field is defined here",
                    "source": {
                        "path": "<haxe-std>/haxe/ds/StringMap.hx",
                        "origin": "external",
                        "line": 46,
                        "column": 11,
                        "endLine": 46,
                        "endColumn": 14,
                    },
                },
                {"message": "error: Null<String> should be Null<Int>", "source": own},
                {"message": "have: (...) -> Null<...>", "source": own},
                {"message": "want: (...) -> Null<...>", "source": own},
            ],
            # The message is Haxe's report with each file named as `source` names it.
            expected_fields={
                "message": f"{site}:10: characters 27-30 : Field get overrides parent class with different or incomplete type\n"
                "<haxe-std>/haxe/ds/StringMap.hx:46: characters 11-14 : ... Base field is defined here\n"
                f"{site}:10: characters 27-30 : ... error: Null<String> should be Null<Int>\n"
                f"{site}:10: characters 27-30 : ... have: (...) -> Null<...>\n"
                f"{site}:10: characters 27-30 : ... want: (...) -> Null<...>"
            },
        )
        # Boom.hx line 10 is "\t\tthrow new haxe.Exception(...);": throw takes columns 3 to 7. Site.hx line 9 is
        # "\t\tBoom.go();": the call takes columns 3 to 11. The exception's text quotes the absolute paths of
        # StdTypes.hx and of Site.hx: JSON names them <haxe-std>/StdTypes.hx and src/pos/check/Site.hx in
        # `problem`, `errors` and `message`; the terminal keeps them absolute. The routes stay in both.
        boom = "src/pos/check/Boom.hx"
        thrown = {"path": boom, "origin": "project", "line": 10, "column": 3, "endLine": 10, "endColumn": 8}
        called = {"path": site, "origin": "project", "line": 9, "column": 3, "endLine": 9, "endColumn": 12}
        routes = "; the routes /wp-json/acme/v1, /users/me and /dev/v1 stay"
        quoted = f"Uncaught exception macro failed reading <haxe-std>/StdTypes.hx and {site}{routes}"
        self.case(
            "a macro exception that quotes absolute paths",
            self.plugin,
            site,
            MACRO_EXCEPTION,
            thrown,
            [
                re.compile(
                    rf"{re.escape(boom)}:10:3: wphx WPHX2002 \[{STAGE}\]: Uncaught exception macro failed reading "
                    rf"(?P<std>/\S+/std)/StdTypes\.hx and (?P<project>/\S+)/{re.escape(site)}{re.escape(routes)}"
                ),
                f"{site}:9:3: Called from here",
                FIX,
            ],
            expected_fields={
                "problem": quoted,
                "errors": [{"message": quoted, "source": thrown}, {"message": "Called from here", "source": called}],
                "message": f"{boom}:10: characters 3-8 : {quoted}\n{site}:9: characters 3-12 : Called from here",
            },
            extra_files={"src/pos/check/Boom.hx": BOOM_MACRO},
        )
        # Line 10 is "\t\tfinal count:Int = \"three\";", which only the private PHP
        # compile types (#if php): the declaration takes columns 3 to 28.
        self.case(
            "code that only the private PHP compile sees",
            self.plugin,
            site,
            PHP_ONLY_ERROR,
            {"path": site, "origin": "project", "line": 10, "column": 3, "endLine": 10, "endColumn": 29},
            [f"{site}:10:3: wphx WPHX5200 [private-php-emission]: String should be Int"] + PRIVATE_FIXES,
            code="WPHX5200",
            stage="private-php-emission",
        )
        self.case(
            "a throw in an object, at which Haxe crashes",
            self.plugin,
            site,
            CRASH,
            None,
            [
                'wphx WPHX5200 [private-php-emission]: Invalid_argument("List.map2")',
                "  fix: Haxe's compiler crashed in `pos.check.Site.start`. It does so at a `throw` that is a value in an object with another "
                'value after it, such as `{minutes: throw "later", servings: 2}`: write the `throw` before the object.',
            ],
            code="WPHX5200",
            stage="private-php-emission",
        )
        # PositionProbe.hx line 6 is "\t\tfinal minutes:String = 25;": Haxe positions
        # the whole declaration with its semicolon, columns 3 to 28. The editor
        # compile types the modules that the block views reach, so the case also
        # imports the probe in CardEditor.hx, right after its package line.
        editor = "src/recipe/cards/editor/PositionProbe.hx"
        views = "src/recipe/cards/editor/CardEditor.hx"
        views_source = (self.example / views).read_text(encoding="utf-8")
        package_line = "package recipe.cards.editor;\n"
        assert views_source.startswith(package_line)
        self.case(
            "an error in the editor package (Genes)",
            self.example,
            editor,
            EDITOR_PROBE,
            {"path": editor, "origin": "project", "line": 6, "column": 3, "endLine": 6, "endColumn": 29},
            [f"{editor}:6:3: wphx WPHX2002 [{STAGE}]: Int should be String", FIX],
            extra_files={views: package_line + "\nimport recipe.cards.editor.PositionProbe;\n" + views_source[len(package_line):]},
        )
        # The editor package has the same check, with the same fixes; the typing compile sees it as stubs, so the editor compile
        # reports it. The browser code of a module outside the package is checked there too, and is not called server code.
        nulls = "src/recipe/cards/editor/EditorNulls.hx"
        cast_form = (
            "This value can be null, and a type check `(value : Type)` takes no null; neither does a required prop, or a prop of an HTML "
            "element or a WordPress component. Say what to use then, such as `value ?? other` or `className={value ?? \"\"}`, or test it "
            "first, such as `if (value == null) return ...;` or `<if {value != null}>...</if>`."
        )
        button = "src/recipe/cards/editor/ButtonView.hx"
        self.case(
            "nullable values in a ButtonProps local, fixed arguments and rest arguments",
            self.example,
            button,
            MAPPED_BUTTON_PROPS,
            {"path": button, "origin": "project", "line": 9, "column": 40, "endLine": 9, "endColumn": 45},
            [
                f"{button}:9:40: wphx WPHX2002 [{STAGE}]: Null safety: Cannot cast nullable value to not nullable type.",
                f"{button}:10:33: Null safety: Cannot cast nullable value to not nullable type.",
                f"{button}:11:36: Null safety: Cannot cast nullable value to not nullable type.",
                f"{button}:11:62: Null safety: Cannot cast nullable value to not nullable type.",
                f"{button}:11:81: Null safety: Cannot cast nullable value to not nullable type.",
                f"{button}:12:68: Null safety: Cannot cast nullable value to not nullable type.",
                f"{button}:19:50: Null safety: Cannot cast nullable value to not nullable type.",
                f"{button}:20:56: Null safety: Cannot cast nullable value to not nullable type.",
                f"{button}:21:68: Null safety: Cannot cast nullable value to not nullable type.",
                f"{button}:22:72: Null safety: Cannot cast nullable value to not nullable type.",
                "  fix: " + cast_form,
            ],
            expected_remediations=[cast_form],
            extra_files={views: package_line + "\nimport recipe.cards.editor.ButtonView;\n" + views_source[len(package_line):]},
        )
        helper = "src/recipe/cards/Labels.hx"
        text_error = 'Cannot pass nullable value to not-nullable argument "value" of function "addToText".'
        text_form = (
            "This value can be null, and the text would then hold the word `null`. Say what to write then, such as `\"On \" + (value ?? \"\")` or "
            "`'On ${value ?? \"\"}'`, or test it first, such as `if (value == null) return ...;`."
        )
        value_form = "This value can be null. Test it first, such as `if (value == null) return ...;`, or say what to use then: `value ?? other`."
        list_error = 'Cannot access "length" of a nullable value.'
        found = (
            (helper, "8:3", "Cannot return nullable value of Null<String> as String", value_form),
            # A function that makes the list null while `map` reads it.
            (nulls, "43", ITEM_ERROR, LIST_FORM),
            (nulls, "59:4", "Cannot return nullable value of wordpress.hx.gutenberg.browser.BrowserNode as wordpress.hx.gutenberg.browser.BrowserNode",
             "A `BrowserNode` is an element, never null. A component that can show nothing returns `ReactNode`, which includes null: "
             "`static function Note(props:NoteProps):ReactNode`. An edit or save view returns an empty element: `<></>`."),
            (nulls, "16:28", "Cannot cast nullable value to not nullable type.", cast_form),
            (nulls, "17:87", 'Cannot pass nullable value to not-nullable argument "names" of function "first".', value_form),
            (nulls, "12:19", text_error, text_form),
            (nulls, "13:16", text_error, text_form),
            (nulls, "14:8", list_error, LIST_FORM),
            (nulls, "15:23", "Cannot cast nullable value to not nullable type.", cast_form),
            # At the list, not in the code of `map` and `filter` that Haxe inlines; a local has Haxe's own two errors, over the whole call.
            (nulls, "27:16", list_error, LIST_FORM),
            (nulls, "28:16", list_error, LIST_FORM),
            (nulls, "28:16", ITEM_ERROR, LIST_FORM),
            # A state that takes no null, set to one: in a branch, and by a call, which Genes puts into a variable of its own.
            (nulls, "29:12", "Cannot assign nullable value here.", value_form),
            (nulls, "30:12", "Cannot assign nullable value here.", value_form),
            (nulls, "32:12", 'Cannot pass nullable value to not-nullable argument of function "second".',
             "This state takes no null, and the value that `set` gets can be null. Say what to set then, such as `state.set(value ?? \"\")`, "
             "or let the state start as `useState((null : Null<String>))`, which takes one."),
            (nulls, "34:18", list_error, LIST_FORM),
            (nulls, "35:18", list_error, LIST_FORM),
            (nulls, "36:8", list_error, LIST_FORM),
            (nulls, "36:8", ITEM_ERROR, LIST_FORM),
            (nulls, "37:9", 'Cannot use nullable value as condition in "if".',
             "This value can be null, as an optional `?active:Bool` is when it was not given. Say that it must be true: `if (value == true)`, "
             "or `<if {value == true}>` in a view."),
            (nulls, "26:19", list_error, LIST_FORM),
        )  # fmt: skip
        forms = list(dict.fromkeys(form for _file, _at, _message, form in found))
        self.case(
            "values that can be null in the editor package (Genes)",
            self.example,
            nulls,
            EDITOR_NULLS,
            {"path": helper, "origin": "project", "line": 8, "column": 3, "endLine": 8, "endColumn": 22},
            [
                f"{file}:{at}: " + (f"wphx WPHX2002 [{STAGE}]: " if index == 0 else "") + "Null safety: " + message
                for index, (file, at, message, _form) in enumerate(found)
            ] + ["  fix: " + form for form in forms],
            expected_remediations=forms,
            extra_files={
                views: package_line + "\nimport recipe.cards.editor.EditorFine;\nimport recipe.cards.editor.EditorNulls;\n" + views_source[len(package_line):],
                "src/recipe/cards/editor/EditorFine.hx": EDITOR_NULLS_HANDLED,
                "src/recipe/cards/Labels.hx": EDITOR_NULLS_HELPER,
                "src/recipe/cards/Dish.hx": EDITOR_NULLS_ATTRIBUTES,
            },
        )
        # PositionProbe.hx line 5 is "\toverride public function toString():Int {":
        # toString takes columns 27 to 34. tink_core 2.1.1's src/tink/core/Error.hx
        # has "  public function toString() {" on line 75: toString takes columns
        # 19 to 26. The library's haxelib.json is in the directory above src, so
        # JSON names the file <haxelib:tink_core>/src/tink/core/Error.hx, in the
        # note and in the message; the terminal shows its absolute path.
        own = {"path": editor, "origin": "project", "line": 5, "column": 27, "endLine": 5, "endColumn": 35}
        base = {
            "path": "<haxelib:tink_core>/src/tink/core/Error.hx",
            "origin": "external",
            "line": 75,
            "column": 19,
            "endLine": 75,
            "endColumn": 27,
        }
        self.case(
            "an override in the editor package whose note is in a Haxe library",
            self.example,
            editor,
            LIBRARY_PROBE,
            own,
            [
                f"{editor}:5:27: wphx WPHX2002 [{STAGE}]: Field toString overrides parent class with different or incomplete type",
                re.compile(r"  \.\.\. (?P<library>/\S+)/src/tink/core/Error\.hx:75:19: Base field is defined here"),
                "  ... error: Int should be String",
                "  ... have: (...) -> Int",
                "  ... want: (...) -> String",
                FIX,
            ],
            expected_notes=[
                {"message": "Base field is defined here", "source": base},
                {"message": "error: Int should be String", "source": own},
                {"message": "have: (...) -> Int", "source": own},
                {"message": "want: (...) -> String", "source": own},
            ],
            expected_fields={
                "message": f"{editor}:5: characters 27-35 : Field toString overrides parent class with different or incomplete type\n"
                "<haxelib:tink_core>/src/tink/core/Error.hx:75: characters 19-27 : ... Base field is defined here\n"
                f"{editor}:5: characters 27-35 : ... error: Int should be String\n"
                f"{editor}:5: characters 27-35 : ... have: (...) -> Int\n"
                f"{editor}:5: characters 27-35 : ... want: (...) -> String"
            },
            extra_files={views: package_line + "\nimport recipe.cards.editor.PositionProbe;\n" + views_source[len(package_line):]},
        )
        # PositionProbe.hx line 6 is "\t\treturn dish + dish.lastIndexOf('!');": the
        # call takes columns 17 to 37.
        markup = "src/recipe/cards/markup/PositionProbe.hx"
        self.case(
            "code in the markup package that reflaxe.php refuses",
            self.example,
            markup,
            MARKUP_PROBE,
            {"path": markup, "origin": "project", "line": 6, "column": 17, "endLine": 6, "endColumn": 38},
            [
                f"{markup}:6:17: wphx WPHX2002 [{STAGE}]: reflaxe.php does not compile this use of String.lastIndexOf; "
                "of String it compiles length, toUpperCase, toLowerCase, charAt, indexOf, substr, substring and split",
                MARKUP_FIX,
            ],
        )


    def warnings(self) -> None:
        """Each project warning belongs to the successful typing stage and points at the quoted name."""
        path = "src/pos/check/Site.hx"
        site = self.plugin / path
        panel = site.parent / "editor/Panel.hx"
        panel.parent.mkdir(exist_ok=True)
        panel.write_text(WARNING_PANEL, encoding="utf-8")
        (site.parent / "Task.hx").write_text("package pos.check;\n\n@:structInit final class Task {}\n", encoding="utf-8")
        site.write_text(WARNING_SIDEBAR, encoding="utf-8")
        build = subprocess.run(
            self.executable + ["build", "--json"], cwd=self.plugin, text=True, capture_output=True, check=False, timeout=600
        )
        self.check_warnings(build, path, [("WPHX7611", 9, '"pos_check_task"', "Write the post type class `Task`")])

        # A hook-only plugin with an unused editor package would also report WPHX3507.
        panel.unlink()
        site.write_text(WARNING_HOOKS, encoding="utf-8")
        machine, terminal = self.check(self.plugin)
        expected = [
            ("WPHX7119", 6, '"add_term_relationship"', "Use `CoreHooks.addTermRelationship`"),
            ("WPHX7120", 7, '"dashboard_secondary_items"', "Check that this contract fits"),
        ]
        self.check_warnings(machine, path, expected)
        lines = terminal.stderr.splitlines()
        if terminal.returncode != 0 or len(lines) != 4:
            raise SystemExit(f"expected two warnings with fixes, got exit {terminal.returncode}: {lines}")
        for index, (code, line, token, fix) in enumerate(expected):
            column = WARNING_HOOKS.splitlines()[line - 1].index(token) + 1
            heading = f"{path}:{line}:{column}: wphx warning {code} [{STAGE}]: "
            if not lines[2 * index].startswith(heading) or not lines[2 * index + 1].startswith("  fix: " + fix):
                raise SystemExit(f"expected {heading} and its fix, got {lines}")
        print("✓ positioned project warnings in successful builds and checks")

    def check_warnings(self, run: subprocess.CompletedProcess[str], path: str, expected: list[tuple[str, int, str, str]]) -> None:
        if run.returncode != 0:
            raise SystemExit(f"expected a successful compile, got {run.returncode}: {run.stdout}{run.stderr}")
        events = [json.loads(line) for line in run.stdout.splitlines()]
        self.contract.validate_cli_run(events, self.validator, exit_code=0, machine_roots=self.machine_roots)
        started, finished = [e for e in events if e["stage"] == STAGE and e["event"] in ("stage-started", "stage-completed")]
        warnings = [e for e in events if e["event"] == "diagnostic"]
        if len(warnings) != len(expected):
            raise SystemExit(f"expected {len(expected)} warning diagnostics, got {warnings}")
        source = (self.plugin / path).read_text(encoding="utf-8").splitlines()
        for event, (code, line, token, fix) in zip(warnings, expected):
            diagnostic = event["payload"]["diagnostic"]
            column = source[line - 1].index(token) + 1
            position = {"path": path, "origin": "project", "line": line, "column": column, "endLine": line, "endColumn": column + len(token)}
            if not (
                event["stage"] == STAGE and event["status"] == "running"
                and started["sequence"] < event["sequence"] < finished["sequence"]
                and event["payload"].get("buildId") == started["payload"]["buildId"]
                and diagnostic["severity"] == "warning" and diagnostic["code"] == code
                and diagnostic.get("source") == position and "errors" not in diagnostic
                and diagnostic["reference"].endswith("#" + code.lower())
                and len(diagnostic["remediations"]) == 1 and diagnostic["remediations"][0].startswith(fix)
            ):
                raise SystemExit(f"expected {code} at {position} with its fix, got {event}")

    def other_output(self) -> None:
        """`wphx doctor --json` and the JSON error of a command outside a project name no file by its absolute path."""
        runs = {
            "doctor --json": subprocess.run(
                self.executable + ["doctor", "--json"], cwd=self.plugin, text=True, capture_output=True, check=False, timeout=600
            ),
            "a scaffold into a missing directory": subprocess.run(
                self.executable + ["new", "plugin", "pos-other", "--project", str(self.plugin.parent / "missing" / "here"), "--json"],
                text=True,
                capture_output=True,
                check=False,
                timeout=600,
            ),
        }
        for name, run in runs.items():
            documents = [json.loads(line) for line in (run.stdout + run.stderr).splitlines() if line.startswith("{")]
            problems = [] if documents else ["it printed no JSON"]
            for document in documents:
                try:
                    self.contract.validate_no_machine_paths(document, name, self.machine_roots)
                except Exception as error:  # the contract module's ContractError
                    problems.append(str(error))
            if problems:
                self.failures.append(name + ": " + "; ".join(problems))
                print(f"✗ {name}")
            else:
                print(f"✓ {name}")


def main() -> None:
    executable = [sys.argv[1]] if len(sys.argv) > 1 else ["node", str(PACKAGE / "build/wphx.js")]
    check_parser()
    temporary_parent = Path(os.environ.get("TMPDIR", "/tmp")).resolve()
    with tempfile.TemporaryDirectory(prefix="wordpresshx-diagnostic-positions-", dir=temporary_parent) as directory:
        checks = Checks(executable, Path(directory).resolve())
        checks.run()
        checks.other_output()
        checks.warnings()
    if checks.failures:
        raise SystemExit("diagnostic position checks failed:\n" + "\n".join(checks.failures))
    print("diagnostic position checks passed")


if __name__ == "__main__":
    main()
