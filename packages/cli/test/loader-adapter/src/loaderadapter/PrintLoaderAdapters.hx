package loaderadapter;

import reflaxe.php.ir.PhpClass;
import reflaxe.php.ir.PhpClassKind;
import reflaxe.php.ir.PhpDeclaration;
import reflaxe.php.ir.PhpFile;
import reflaxe.php.ir.PhpIdentifier;
import reflaxe.php.ir.PhpMethod;
import reflaxe.php.ir.PhpQualifiedName;
import reflaxe.php.ir.PhpSourceRange;
import wordpress.hx.compiler.php.profile.WordPressPhpPrinter;
import wordpresshx.cli.project.PluginBlockRender;
import wordpresshx.cli.project.PluginBlockRenderAdapter;
import wordpresshx.cli.project.PluginLoaderAdapter;
import wordpresshx.cli.project.PluginRestAdapter;
import wordpresshx.plan.PluginPlan;

/**
	Prints the render adapters and loader methods of six dynamic blocks:
	`probe-plugin/shelf`, whose loader takes the attributes record and
	returns a list of records with an enum abstract field;
	`probe-plugin/note`, whose loader takes nothing and returns one
	record; and `probe-plugin/framed-shelf`, whose loader takes the context,
	whose render function also takes the block's context and inner
	content before the loader's result; `probe-plugin/titles`, whose
	loader returns an `Array<String>`; `probe-plugin/links`, whose loader
	returns a list of records with two links; and
	`probe-plugin/picked-shelf`, the shelf with a closed set as its
	`label`. The runner in test-project-api.py
	calls the first two with stand-ins for the private runtime and the
	markup classes.
**/
final class PrintLoaderAdapters {
	static function main():Void {
		final shelfLoader:PluginLoader = {
			className: "probe.Shelves",
			methodName: "newest",
			attributesName: "shelf",
			contextName: null,
			settings: [],
			result: ResponseList(ResponseRecord([
				{name: "id", type: ResponseValue(HookInt)},
				{name: "title", type: ResponseValue(HookString)},
				{name: "status", type: ResponseStringEnum(["publish", "draft"])}
			])),
			parameter: "posts",
			location: range(3, 2, 5, 3)
		};
		final noteLoader:PluginLoader = {
			className: "probe.Shelves",
			methodName: "note",
			attributesName: null,
			contextName: null,
			settings: [],
			result: ResponseRecord([
				{name: "title", type: ResponseValue(HookString)},
				{name: "done", type: ResponseValue(HookBool)}
			]),
			parameter: "note",
			location: range(7, 2, 9, 3)
		};
		final titlesLoader:PluginLoader = {
			className: "probe.Shelves",
			methodName: "titles",
			attributesName: null,
			contextName: null,
			settings: [],
			result: ResponseList(ResponseValue(HookString)),
			parameter: "titles",
			location: range(11, 2, 13, 3)
		};
		final linksLoader:PluginLoader = {
			className: "probe.Shelves",
			methodName: "links",
			attributesName: null,
			contextName: null,
			settings: [],
			result: ResponseList(ResponseRecord([
				{name: "title", type: ResponseValue(HookString)},
				{name: "link", type: ResponseUrl},
				{name: "image", type: ResponseUrl}
			])),
			parameter: "posts",
			location: range(15, 2, 17, 3)
		};
		final links:PluginBlockRender = {
			className: "probe.markup.LinksView",
			methodName: "render",
			attributesName: "noted",
			attributesClass: "probe.Noted",
			parameters: [{name: "shown", value: BlockBool(true)}],
			context: null,
			takesContent: false,
			settings: [],
			loader: linksLoader
		};
		final titles:PluginBlockRender = {
			className: "probe.markup.TitlesView",
			methodName: "render",
			attributesName: "noted",
			attributesClass: "probe.Noted",
			parameters: [{name: "shown", value: BlockBool(true)}],
			context: null,
			takesContent: false,
			settings: [],
			loader: titlesLoader
		};
		final shelf:PluginBlockRender = {
			className: "probe.markup.ShelfView",
			methodName: "render",
			attributesName: "shelf",
			attributesClass: "probe.Shelf",
			parameters: [{name: "size", value: BlockInt(3)}, {name: "label", value: BlockString("Shelf")}],
			context: null,
			takesContent: false,
			settings: [],
			loader: shelfLoader
		};
		final note:PluginBlockRender = {
			className: "probe.markup.NoteView",
			methodName: "render",
			attributesName: "noted",
			attributesClass: "probe.Noted",
			parameters: [{name: "shown", value: BlockBool(true)}],
			context: null,
			takesContent: false,
			settings: [],
			loader: noteLoader
		};
		final framed:PluginBlockRender = {
			className: "probe.markup.ShelfView",
			methodName: "framed",
			attributesName: "shelf",
			attributesClass: "probe.Shelf",
			parameters: [{name: "size", value: BlockInt(3)}, {name: "label", value: BlockString("Shelf")}],
			context: {
				className: "probe.ShelfContext",
				fields: [
					{name: "postId", key: null, value: ContextInt(0)},
					{name: "featured", key: "probe-plugin/featured", value: ContextBool(false)}
				]
			},
			takesContent: true,
			settings: [],
			loader: {
				className: shelfLoader.className,
				methodName: "inContext",
				attributesName: "shelf",
				contextName: "context",
				settings: [],
				result: shelfLoader.result,
				parameter: "posts",
				location: range(19, 2, 21, 3)
			}
		};
		final picked:PluginBlockRender = {
			className: "probe.markup.ShelfView",
			methodName: "render",
			attributesName: "shelf",
			attributesClass: "probe.Shelf",
			parameters: [
				{name: "size", value: BlockInt(3)},
				{name: "label", value: BlockChoice("Top", ["Low", "Top"])}
			],
			context: null,
			takesContent: false,
			settings: [],
			loader: shelfLoader
		};
		final blocks:Array<{name:String, render:PluginBlockRender}> = [
			{name: "probe-plugin/shelf", render: shelf},
			{name: "probe-plugin/note", render: note},
			{name: "probe-plugin/framed-shelf", render: framed},
			{name: "probe-plugin/titles", render: titles},
			{name: "probe-plugin/links", render: links},
			{name: "probe-plugin/picked-shelf", render: picked}
		];
		final plan:PluginPlan = {
			slug: "probe-plugin",
			profile: "wp70-release",
			name: "Probe Plugin",
			description: "Probe Plugin generated by WordPressHx.",
			version: "1.0.0",
			author: "WordPressHx project",
			license: "GPL-2.0-or-later",
			updateUri: "false",
			php: {
				namespace: "Acme\\Probe"
			},
			location: {
				path: "src/probe/Site.hx",
				startLine: 1,
				startColumn: 1,
				endLine: 1,
				endColumn: 2
			},
			hookContracts: [],
			hooks: [],
			routes: [],
			settingsPages: [],
			postTypes: [],
			taxonomies: [],
			blocks: [],
			editor: [],
			lifecycle: {
				activate: null,
				deactivate: null,
				uninstall: null,
				keepDataOnUninstall: false
			},
			notices: [],
			externPhp: [],
			adminPages: []
		};
		final source = PhpSourceRange.at("src/probe/Site.hx", 1, 1, 1, 2);
		// The private runtime's classes under one prefix, as in the REST adapter test.
		final privateClass = (className:String) -> "Acme\\Probe\\Runtime\\" + className.split(".").pop();
		final methods:Array<PhpMethod> = [];
		for (block in blocks) {
			final render = block.render;
			{
				methods.push(PluginBlockRenderAdapter.method(plan, block.name, render, "Acme\\Probe\\Markup\\" + render.className.split(".").pop(),
					privateClass));
				final loader = PluginBlockRenderAdapter.loaderMethod(plan, block.name, render, privateClass);
				if (loader != null) {
					methods.push(loader);
				}
			}
		}
		methods.push(PluginRestAdapter.itemsMethod("\\Acme\\Probe\\Runtime\\Array_hx", source));
		methods.push(PluginLoaderAdapter.urlMethod(plan));
		// As the CLI emits it once for a plugin with dynamic blocks (PluginEmitter).
		methods.push(PluginBlockRenderAdapter.wrapperMethod(plan));
		final bridge = new PhpClass(PhpClassKindClass, PhpIdentifier.named("PrivateBridge"), source, null, [], [], methods);
		final file = new PhpFile("includes/PrivateBridge.php", PhpQualifiedName.relative("Acme\\Probe"), true, [PhpClassDeclaration(bridge)]);
		Sys.print(new WordPressPhpPrinter().print(file).source);
	}

	static function range(startLine:Int, startColumn:Int, endLine:Int, endColumn:Int):PluginSourceRange {
		return {
			path: "src/probe/Shelves.hx",
			startLine: startLine,
			startColumn: startColumn,
			endLine: endLine,
			endColumn: endColumn
		};
	}
}
