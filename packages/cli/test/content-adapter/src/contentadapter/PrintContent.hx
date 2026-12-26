package contentadapter;

import reflaxe.php.ir.PhpClass;
import reflaxe.php.ir.PhpClassKind;
import reflaxe.php.ir.PhpDeclaration;
import reflaxe.php.ir.PhpFile;
import reflaxe.php.ir.PhpIdentifier;
import reflaxe.php.ir.PhpSourceRange;
import reflaxe.php.ir.PhpStmt;
import wordpress.hx.compiler.php.profile.WordPressHookKind;
import wordpress.hx.compiler.php.profile.WordPressPhpPrinter;
import wordpresshx.cli.project.PluginContentAdapter;
import wordpresshx.cli.project.PluginHookAdapter;
import wordpresshx.cli.project.PluginPhpTarget;
import wordpresshx.plan.PluginPlan;

/**
	Prints the post type methods for two post types, as the CLI's generator
	writes them into PrivateBridge.php, then their native registration, as
	it writes register-adapters.php. `probe_task` has a menu icon, an
	archive, and nine meta values: a `String` and a `Bool` that typed Haxe
	methods sanitize, an `Int` that also needs `manage_options`, with a
	negative default, an `Int` that a typed Haxe method sanitizes, a
	`String` that a typed Haxe method sanitizes and that also needs
	`manage_options`, a `Bool` that also needs it, with the default
	`true`, and a `String` that needs it too, whose default ` nobody ` the
	Haxe method that trims would change; then two closed sets: `shelf`,
	whose words a typed Haxe method takes and gives, and `desk`, which
	needs `manage_options`. The five that need it give the
	type a filter of its REST updates. `probe_note` is hierarchical, supports no editor feature and
	has no meta. The taxonomy `probe_topic` is hierarchical and attached to
	`probe_task` and core's posts, and `probe_label` is flat and attached to
	`probe_note`. Then the same for a plugin whose only content is the
	taxonomy `probe_topic`, attached to core's posts. Then a plugin with
	`probe_message`, a type that is hidden from visitors, whose meta value
	needs `manage_options`; the taxonomy `probe_reason` is attached to it
	only, and `probe_topic` also to core's posts. After each, the
	methods' signatures for the private runtime manifest.
**/
final class PrintContent {
	static function main():Void {
		final task:PluginPostType = {
			className: "probe.Task",
			name: "probe_task",
			namedType: true,
			slug: "task",
			namedSlug: false,
			singular: "Task",
			plural: "Tasks",
			supports: [SupportsTitle, SupportsEditor, SupportsCustomFields],
			hierarchical: false,
			hasArchive: true,
			hiddenFromVisitors: false,
			menuIcon: "list-view",
			meta: [
				meta("due", "_probe_plugin_due", "Due date", StringMeta(""), callback("cleanDue", HookString, 4), null, 4),
				meta("done", "_probe_plugin_done", "Done", BoolMeta(false), callback("keepDone", HookBool, 8), null, 5),
				meta("estimate", "_probe_plugin_estimate", "Estimate", IntMeta(-1), null, "manage_options", 6),
				meta("points", "_probe_plugin_points", "Points", IntMeta(0), callback("scorePoints", HookInt, 12), null, 7),
				meta("owner", "_probe_plugin_owner", "Owner", StringMeta("nobody"), callback("cleanDue", HookString, 4), "manage_options", 8),
				meta("approved", "_probe_plugin_approved", "Approved", BoolMeta(true), null, "manage_options", 9),
				meta("reviewer", "_probe_plugin_reviewer", "Reviewer", StringMeta(" nobody "), callback("cleanDue", HookString, 4), "manage_options", 10),
				meta("shelf", "_probe_plugin_shelf", "Shelf", ChoiceMeta("fiction", ["fiction", "non-fiction"]), callback("cleanShelf", HookString, 16), null,
					11),
				meta("desk", "_probe_plugin_desk", "Desk", ChoiceMeta("", ["", "north"]), null, "manage_options", 12)
			],
			location: range("src/probe/Site.hx", 6, 4, 9, 6)
		};
		final note:PluginPostType = {
			className: "probe.FieldNote",
			name: "probe_note",
			namedType: true,
			slug: "field-note",
			namedSlug: false,
			singular: "Field note",
			plural: "Field notes",
			supports: [],
			hierarchical: true,
			hasArchive: false,
			hiddenFromVisitors: false,
			menuIcon: "",
			meta: [],
			location: range("src/probe/Site.hx", 10, 4, 10, 60)
		};
		final topic:PluginTaxonomy = {
			className: "probe.Topic",
			name: "probe_topic",
			namedTaxonomy: true,
			slug: "topic",
			namedSlug: false,
			singular: "Topic",
			plural: "Topics",
			postTypes: ["probe_task", "post"],
			hierarchical: true,
			location: range("src/probe/Site.hx", 11, 4, 11, 70)
		};
		final label:PluginTaxonomy = {
			className: "probe.Label",
			name: "probe_label",
			namedTaxonomy: true,
			slug: "label",
			namedSlug: false,
			singular: "Label",
			plural: "Labels",
			postTypes: ["probe_note"],
			hierarchical: false,
			location: range("src/probe/Site.hx", 12, 4, 12, 60)
		};
		print(probePlan([task, note], [topic, label]));
		// A plugin with a taxonomy of core's posts and no post type of its own.
		Sys.print("\n// A plugin with a taxonomy and no post type\n\n");
		print(probePlan([], [
			{
				className: topic.className,
				name: topic.name,
				namedTaxonomy: topic.namedTaxonomy,
				slug: topic.slug,
				namedSlug: false,
				singular: topic.singular,
				plural: topic.plural,
				postTypes: ["post"],
				hierarchical: topic.hierarchical,
				location: topic.location
			}
		]));
		Sys.print("\n// A plugin with a post type that is hidden from visitors\n\n");
		print(probePlan([
			{
				className: "probe.Message",
				name: "probe_message",
				namedType: true,
				slug: "message",
				namedSlug: false,
				singular: "Message",
				plural: "Messages",
				supports: [SupportsTitle, SupportsEditor, SupportsCustomFields],
				hierarchical: false,
				hasArchive: false,
				hiddenFromVisitors: true,
				menuIcon: "email",
				meta: [
					meta("sender", "_probe_plugin_sender", "Sender", StringMeta(""), null, "manage_options", 4)
				],
				location: range("src/probe/Site.hx", 6, 4, 6, 50)
			}
		], [
			{
				className: "probe.Reason",
				name: "probe_reason",
				namedTaxonomy: true,
				slug: "reason",
				namedSlug: false,
				singular: "Reason",
				plural: "Reasons",
				postTypes: ["probe_message"],
				hierarchical: true,
				location: range("src/probe/Site.hx", 7, 4, 7, 60)
			},
			{
				className: topic.className,
				name: topic.name,
				namedTaxonomy: topic.namedTaxonomy,
				slug: topic.slug,
				namedSlug: false,
				singular: topic.singular,
				plural: topic.plural,
				postTypes: ["probe_message", "post"],
				hierarchical: topic.hierarchical,
				location: topic.location
			}
		]));
	}

	/** The adapter methods of `plan` in PrivateBridge.php, its registrations in register-adapters.php, and its manifest signatures. */
	static function print(plan:PluginPlan):Void {
		final privateClass = (className:String) -> "Stock\\" + className.split(".").join("\\");
		final bridge = new PhpClass(PhpClassKindClass, PhpIdentifier.named("PrivateBridge"), PhpSourceRange.at("src/probe/Site.hx", 1, 1, 1, 2), null, [],
			PluginHookAdapter.properties(plan), PluginContentAdapter.methods(plan, privateClass));
		final printer = new WordPressPhpPrinter();
		Sys.print(printer.print(new PhpFile("includes/PrivateBridge.php", PluginPhpTarget.namespace(plan), true, [PhpClassDeclaration(bridge)])).source);
		final registrations:Array<PhpStmt> = [
			for (registration in PluginContentAdapter.registrations(plan))
				PhpExprStmt(PhpFunctionCall(registration.kind == WordPressHookKind.Action ? "\\add_action" : "\\add_filter", [
					PhpString(registration.hookName),
					PhpCallableArray(PhpClassConst("\\Acme\\Probe\\PrivateBridge", "class"), registration.callback),
					PhpInt(registration.priority),
					PhpInt(registration.acceptedArgs)
				]))
		];
		Sys.print(printer.print(new PhpFile("includes/register-adapters.php", null, true, [], registrations)).source);
		Sys.print("// signatures: " + PluginContentAdapter.signatures(plan).join(", ") + "\n");
	}

	static function probePlan(postTypes:Array<PluginPostType>, taxonomies:Array<PluginTaxonomy>):PluginPlan {
		return {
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
			location: range("src/probe/Site.hx", 1, 1, 1, 2),
			hookContracts: [],
			hooks: [],
			routes: [],
			settingsPages: [],
			postTypes: postTypes,
			taxonomies: taxonomies,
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
	}

	static function callback(method:String, type:PluginHookValue, line:Int):PluginHookCallback {
		return {
			className: "probe.Tasks",
			methodName: method,
			parameters: [{name: "value", type: type}],
			settings: [],
			returnType: type,
			location: range("src/probe/Tasks.hx", line, 2, line + 2, 3)
		};
	}

	static function meta(field:String, key:String, label:String, kind:PluginMetaKind, sanitize:Null<PluginHookCallback>, capability:Null<String>,
			line:Int):PluginPostMeta {
		return {
			field: field,
			key: key,
			namedKey: false,
			label: label,
			kind: kind,
			sanitize: sanitize,
			capability: capability,
			location: range("src/probe/Task.hx", line, 2, line, 30)
		};
	}

	static function range(path:String, startLine:Int, startColumn:Int, endLine:Int, endColumn:Int):PluginSourceRange {
		return {
			path: path,
			startLine: startLine,
			startColumn: startColumn,
			endLine: endLine,
			endColumn: endColumn
		};
	}
}
