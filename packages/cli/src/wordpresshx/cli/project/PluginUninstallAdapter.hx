package wordpresshx.cli.project;

import reflaxe.php.ir.PhpArrayEntry;
import reflaxe.php.ir.PhpClosureCapture;
import reflaxe.php.ir.PhpExpr;
import reflaxe.php.ir.PhpFile;
import reflaxe.php.ir.PhpIdentifier;
import reflaxe.php.ir.PhpParameter;
import reflaxe.php.ir.PhpStmt;
import reflaxe.php.ir.PhpType;
import wordpress.hx.compiler.php.profile.WordPressPhpPrinter;
import wordpresshx.plan.PluginPlan;
import wordpresshx.plan.PluginPlanRules;

using wordpresshx.cli.project.PluginPlanTools;

/**
	The plugin's `uninstall.php`, which WordPress includes when a site owner
	deletes the plugin, before it deletes the plugin's files.

	WordPress offers two ways to clean up: an `uninstall.php` file, or a
	callback registered with `register_uninstall_hook`. The file is the one
	core recommends (`wp-includes/plugin.php`): WordPress includes it without
	loading the plugin, it works for a plugin that was never activated, and
	it stores nothing in the `uninstall_plugins` option. An uninstall hook
	instead makes WordPress include the main plugin file, which would
	register every hook of a plugin whose files are about to be deleted.

	On each site, the file calls the plugin's uninstall callback, if it has
	one, and then deletes every option of the plugin's settings, unless the
	plugin keeps its data. It deletes exactly the option names of the plan,
	each of which starts with the plugin's option prefix, and never every
	option that starts with the prefix: a plugin whose slug extends this
	one's has options with the same prefix.

	On multisite, WordPress runs the file once, from the network admin, and
	the plugin's files serve every site of every network. So the file visits
	every site of every network, in pages of `SITE_PAGE` site IDs, switches
	to it, cleans up, and switches back, also when the callback throws; the
	exception then stops the uninstall, the later sites keep their data, and
	WordPress keeps the files. A second deletion cleans the first sites
	again, so the callback must be idempotent.

	A site can hold a second copy of the plugin, for example after an upload
	of a ZIP whose folder has another name. WordPress activates only one of
	them, and both use the same options, tables and posts. So the file keeps
	the data of each site where another copy is active: an installed plugin
	with the same main file name in another folder. It does nothing at all
	where such a copy is active on the site that WordPress runs it from:
	that request has loaded the copy's PHP, which has the names of this
	plugin's.

	The uninstall callback runs in the private runtime, which the file starts
	with `includes/runtime.php`. That file registers none of the plugin's
	hooks. Its site check runs once, on the site WordPress runs the file
	from (the main site of a network). Where the runtime cannot start, the
	file still deletes the options on every site, skips the callback on
	every site, and logs WPHX5207 with the reason.
**/
class PluginUninstallAdapter {
	public static inline final PATH = "uninstall.php";

	/** How many site IDs the file reads at once on multisite. */
	public static inline final SITE_PAGE = 100;

	/** The source of `uninstall.php`, or null when uninstalling has nothing to do. */
	public static function source(plan:PluginPlan, adapterClass:String):Null<String> {
		final options = plan.uninstallOptions();
		final callback = plan.lifecycle.uninstall;
		if (options.length == 0 && callback == null) {
			return null;
		}
		final prefix = PluginPlanRules.optionPrefix(plan.slug);
		final perSite:Array<PhpStmt> = [];
		final statements:Array<PhpStmt> = [];
		addCopyCheck(statements, plan.slug);
		perSite.push(returnIfCopyActive());
		final captures = [new PhpClosureCapture(id("other_copies"))];
		if (callback != null) {
			final identity = callback.identity();
			statements.push(PhpLocal("runtime_status",
				PhpRequire(PhpBinop(".", PhpMagicConst("__DIR__"), PhpString("/" + PluginPhpTarget.RUNTIME_PATH)), false)));
			statements.push(PhpIfElse(PhpBinop("===", PhpBool(true), PhpVar("runtime_status")), [
				PhpRequireOnce(PhpBinop(".", PhpMagicConst("__DIR__"), PhpString("/includes/PrivateBridge.php")))
			], [
				PhpExprStmt(PhpFunctionCall("error_log", [
					PhpString("WPHX5207 "
						+ plan.name
						+ " ("
						+ plan.slug
						+ ") did not run its uninstall callback "
						+ identity
						+ ": its Haxe runtime cannot start on this site."
						+ (options.length > 0 ? " Its settings options are deleted all the same." : ""))
				]))
			]));
			captures.push(new PhpClosureCapture(id("runtime_status")));
			perSite.push(PhpIf(PhpBinop("===", PhpBool(true), PhpVar("runtime_status")), [PhpExprStmt(PhpStaticCall(adapterClass, callback.methodName, []))]));
		}
		for (option in options) {
			if (!PluginPlanRules.validOptionName(option, prefix) || PluginPlanRules.coreOption(option)) {
				throw new wordpresshx.cli.CliFailure("WPHX3304", "uninstall would delete the option " + option + ", which the plugin does not own", 6,
					"php-emission", null, ["Report the typed plugin declaration without publishing the partial artifact."]);
			}
			perSite.push(PhpExprStmt(PhpFunctionCall("delete_option", [PhpString(option)])));
		}
		statements.push(PhpLocal("uninstall_site", PhpClosure([], captures, perSite, true, PhpVoidType)));
		statements.push(PhpIf(PhpNot(PhpFunctionCall("is_multisite", [])), [PhpExprStmt(PhpInvoke(PhpVar("uninstall_site"), [])), PhpReturnVoid]));
		statements.push(PhpLocal("site_offset", PhpInt(0)));
		statements.push(PhpLocal("site_ids", sitePage()));
		statements.push(PhpWhile(PhpBinop("!==", PhpLongArray([]), PhpVar("site_ids")), [
			PhpForeach(PhpVar("site_ids"), "site_id", [
				PhpExprStmt(PhpFunctionCall("switch_to_blog", [PhpVar("site_id")])),
				PhpTryCatch([PhpExprStmt(PhpInvoke(PhpVar("uninstall_site"), []))], "\\Throwable", "cleanup_error",
					[
						PhpExprStmt(PhpFunctionCall("restore_current_blog", [])),
						PhpThrow(PhpVar("cleanup_error"))
					]),
				PhpExprStmt(PhpFunctionCall("restore_current_blog", []))
			]),
			PhpAssign(PhpVar("site_offset"), PhpBinop("+", PhpVar("site_offset"), PhpInt(SITE_PAGE))),
			PhpAssign(PhpVar("site_ids"), sitePage())
		]));
		// In a function, so that the file has no global variable (PluginPrivatePhpProfile.returnOwnScope).
		return new WordPressPhpPrinter().print(new PhpFile(PATH, null, true, [], [
			PhpComment(plan.name + ": what deleting the plugin removes. Generated by WordPressHx from the plugin plan."),
			PhpIf(PhpNot(PhpFunctionCall("defined", [PhpString("WP_UNINSTALL_PLUGIN")])), [PhpReturnVoid]),
			PhpExprStmt(PhpInvoke(PhpParenthesized(PhpClosure([], [], statements, true, PhpVoidType)), []))
		])).source;
	}

	/** Find the other installed copies of the plugin, and stop where one of them is active. */
	static function addCopyCheck(statements:Array<PhpStmt>, slug:String):Void {
		final file = PhpVar("plugin_file");
		final isCopy = PhpBinop("&&", PhpBinop("===", PhpString(slug + ".php"), PhpFunctionCall("basename", [file])),
			PhpBinop("!==", PhpFunctionCall("dirname", [file]), PhpVar("plugin_folder")));
		statements.push(PhpComment("Another copy of the plugin, in another folder, uses the same data. Where one is active, the data stays."));
		// The first folder: a plugin can hold this one in a deeper folder, and its main file can have the same name.
		statements.push(PhpLocal("plugin_folder",
			PhpArrayRead(PhpFunctionCall("explode", [PhpString("/"), PhpFunctionCall("plugin_basename", [PhpMagicConst("__DIR__")])]), PhpInt(0))));
		statements.push(PhpLocal("other_copies", PhpFunctionCall("array_filter", [
			PhpFunctionCall("array_keys", [PhpFunctionCall("get_plugins", [])]),
			PhpClosure([PhpParameter.named(id("plugin_file"), PhpStringType)], [new PhpClosureCapture(id("plugin_folder"))], [PhpReturn(isCopy)], true,
				PhpBoolType)
		])));
		statements.push(returnIfCopyActive());
	}

	/** Return where another copy is active on the current site. */
	static function returnIfCopyActive():PhpStmt {
		return PhpForeach(PhpVar("other_copies"), "other_copy", [
			PhpIf(PhpFunctionCall("is_plugin_active", [PhpVar("other_copy")]), [PhpReturnVoid])
		]);
	}

	/** The next page of site IDs of every network, in ID order, from `$site_offset`. */
	static function sitePage():PhpExpr {
		final arguments:Array<PhpArrayEntry> = [
			entry("fields", PhpString("ids")),
			entry("number", PhpInt(SITE_PAGE)),
			entry("offset", PhpVar("site_offset")),
			entry("network_id", PhpInt(0)),
			entry("update_site_meta_cache", PhpBool(false))
		];
		return PhpFunctionCall("get_sites", [PhpLongArray(arguments)]);
	}

	static function entry(key:String, value:PhpExpr):PhpArrayEntry {
		return {key: PhpString(key), value: value};
	}

	static function id(value:String):PhpIdentifier {
		return PhpIdentifier.named(value);
	}
}
