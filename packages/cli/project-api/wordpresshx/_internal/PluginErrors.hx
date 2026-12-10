package wordpresshx._internal;

import wordpresshx._internal.PluginError.PluginError0;
import wordpresshx._internal.PluginError.PluginError1;
import wordpresshx._internal.PluginError.PluginError2;

/**
	Every mistake that the project API refuses at compile time, with its
	stable code. One entry is one mistake; several places may report it,
	each naming what the author wrote.

	The codes are `WPHX7000` to `WPHX7999`, one hundred for each area:

	- `WPHX70nn`: `WordPress.plugin` and its options, and the rules that every
	  declaration shares (options, literals, callbacks, the plugin plan);
	- `WPHX71nn`: hooks;
	- `WPHX72nn`: REST routes;
	- `WPHX73nn`: settings pages;
	- `WPHX74nn`: blocks, and the root element of a dynamic block's markup;
	- `WPHX75nn`: loaders;
	- `WPHX76nn`: editor entries and browser code;
	- `WPHX77nn`: the markup package;
	- `WPHX78nn`: activation, deactivation and uninstall (`7800`-`7849`),
	  and translations (`7850`-`7899`);
	- `WPHX79nn`: the program that `wphx test` runs.

	A code is never renumbered and never reused: authors, tools and AI agents
	search for it. A new mistake takes the next free code of its area, and
	its entry goes after the entry with the next lower code. When the API no
	longer reports a mistake, its entry goes and its code moves to `retired`.

	The voice of every entry and report:

	- the problem names the offending thing and states what was found
	  ("`keepDataOnUninstall` is `shouldKeep`"), says which rule failed when
	  the check knows, and gives at most one short reason;
	- the fix is one action that starts with a verb, names the author's own
	  things through `{0}` and `{1}`, does not restate the problem, and gives
	  an example to type where one helps;
	- code tokens are in backticks, and no words name WordPressHx internals;
	  background goes in the CLI README.

	`packages/cli/scripts/plugin-error-codes.py` checks the codes and the
	words, that every entry is reported from at least one place, and that
	the table in the CLI README is the one printed from this list.
**/
final class PluginErrors {
	/** Every entry below, in order. */
	public static final all:Array<PluginError> = [];

	/** Codes that the API no longer reports. They are never given to another mistake. */
	public static final retired:Array<String> = [];

	/** Where to report a defect of WordPressHx itself. */
	static inline final ISSUES = "https://github.com/fullofcaffeine/wordpresshx/issues";

	// WPHX70nn: WordPress.plugin and its options, and the rules that every declaration shares.
	public static final SecondPlugin = entry0("WPHX7001", "A project declares `WordPress.plugin` twice", "Remove this `WordPress.plugin` call");

	public static final WrongProfile = entry0("WPHX7002", "The project's `profile.id` is not a WordPress version that `WordPress.plugin` builds for",
		"Set `profile.id` in `wordpress-hx.json` to `wp70-release`");

	public static final InvalidProjectId = entry1("WPHX7003", "The `projectId` in `wordpress-hx.json` cannot be a WordPress plugin slug",
		"Set `projectId` in `wordpress-hx.json` to `{0}`");

	public static final PluginOutsideEntryPoint = entry1("WPHX7004", "`WordPress.plugin` is declared outside the project's entry point class",
		"Move this `WordPress.plugin` call into `{0}`");

	public static final PlanDiffers = entry0("WPHX7005", "The plugin plan differs from the `WordPress.plugin` declaration it was written from",
		"Remove any project macro or `#if` that changes `WordPress.plugin` between builds; if there is none, report it at " + ISSUES);

	public static final OptionTwice = entry1("WPHX7006", "A declaration sets one option twice", "Remove one of the two `{0}` fields");

	public static final UnknownOption = entry2("WPHX7007", "A declaration has an option that does not exist", "Rename `{0}` to `{1}`");

	public static final NotStringLiteral = entry1("WPHX7008", "A value that wphx reads while it builds is not a string literal",
		"Write it as a string literal in quotes, such as `{0}`");

	public static final UpdateUriNotHttps = entry1("WPHX7009", "`WordPress.plugin` `updateUri` is not an https address with a host",
		"Set `updateUri` to `{0}`");

	public static final CoreRestNamespace = entry1("WPHX7010", "The plugin's default REST namespace is one in which WordPress registers its own routes",
		"Add `restNamespace: \"{0}\"` to `WordPress.plugin`");

	public static final RestNamespaceWithoutRoutes = entry0("WPHX7011", "`WordPress.plugin` sets `restNamespace` but declares no routes",
		"Remove `restNamespace`");

	public static final OptionsNotObject = entry1("WPHX7012", "The options of a declaration are not an object literal",
		"Write the options as an object literal in the call, such as `{0}`");

	public static final NotBuiltByWphx = entry0("WPHX7013", "The project is compiled without the values that wphx passes to Haxe",
		"Build the project with `wphx build`, `wphx check` or `wphx test` instead of running `haxe` yourself");

	public static final EntryPointWithoutPlugin = entry1("WPHX7014", "The project's entry point class declares no `WordPress.plugin`",
		"Declare the plugin in `{0}`, such as `public static final definition = WordPress.plugin();`");

	public static final WordPressHxDefect = entry0("WPHX7015", "A check inside WordPressHx failed, which is a defect in WordPressHx and not in the plugin",
		"Report this message at " + ISSUES);

	public static final UnsafeHeaderValue = entry1("WPHX7016", "A plugin header value is empty, has a space at one end, or contains `*/`",
		"Write `{0}` with no space at either end and without `*/`");

	public static final HeaderValueNotAscii = entry2("WPHX7017", "A plugin header value has a character outside printable ASCII",
		"Replace `{0}` in `{1}` with ASCII characters");

	public static final InvalidVersion = entry0("WPHX7018", "`WordPress.plugin` `version` is not a semantic version",
		"Set `version` to a version such as `1.0.0` or `1.0.0-beta.1`");

	public static final InvalidPhpNamespace = entry1("WPHX7019", "`WordPress.plugin` `namespace` is not a PHP namespace", "Set `namespace` to `{0}`");

	public static final CallbackInMarkupPackage = entry2("WPHX7020", "A server callback is in the markup package", "Move `{0}` to a class outside `{1}`");

	public static final CallbackInEditorPackage = entry2("WPHX7021", "A server callback is in the editor package", "Move `{0}` to a class outside `{1}`");

	public static final IgnoredResult = entry1("WPHX7022", "A callback returns a value that WordPress ignores", "Change the return type of `{0}` to `Void`");

	// WPHX74nn: blocks, and the root element of a dynamic block's markup.
	public static final BlockRootNotOneElement = entry0("WPHX7401", "A dynamic block's render function returns something other than one element",
		"Wrap what this `return` gives in one element, such as `<section>...</section>`");

	// WPHX7800-7849: activation, deactivation and uninstall.
	public static final KeepDataNotLiteral = entry0("WPHX7801", "`keepDataOnUninstall` is not the literal `true` or `false`",
		"Write `keepDataOnUninstall: true` or `keepDataOnUninstall: false`");

	public static final KeepDataWithoutSettings = entry0("WPHX7802", "`keepDataOnUninstall` is set, but the plugin has no settings to keep",
		"Remove `keepDataOnUninstall`");

	public static final UninstallTakesParameters = entry1("WPHX7803", "The `onUninstall` callback takes parameters", "Remove the parameters of `{0}`");

	// WPHX7850-7899: translations.
	public static final TranslationInInitializer = entry1("WPHX7851", "`tr` or `trn` runs where a class loads, before WordPress may load translations",
		"Move the `{0}` call into a hook callback, route handler or render function");

	public static final TooManyTranslationValues = entry0("WPHX7852", "A translated text holds more values than `tr` takes", "Split the text into two texts");

	public static final PluralCountType = entry0("WPHX7853", "The count of `trn` is not an `Int`", "Pass an `Int` as the count, such as `items.length`");

	public static final NullablePluralCount = entry1("WPHX7854", "The count of `trn` may be null", "Pass `{0} ?? 0` as the count");

	public static final TranslationOptionText = entry1("WPHX7855", "An option of `tr` or `trn` is empty or has a line break",
		"Write the option as one line of text, such as `{0}`");

	public static final TranslatorCommentEndsComment = entry0("WPHX7856", "A comment for translators contains `*/`", "Remove `*/` from the comment");

	public static final TranslationComputedValue = entry1("WPHX7857", "A translated text holds a value that is not a name or a field read",
		"Assign `{0}` to a local first, such as `final value = {0};`, and write `$value` in the text");

	public static final TranslationControlCharacter = entry1("WPHX7858", "A translated text contains a line break or another control character",
		"Split the text at `{0}` into texts of one line each");

	public static final HandWrittenConversion = entry1("WPHX7859", "A translated text contains a `printf` conversion such as `%s`",
		"Replace `{0}` with a value written as `$name`");

	public static final TranslationWithoutWords = entry1("WPHX7860", "A translated text holds only values and no words", "Print the value without `{0}`");

	public static final NullableTranslationValue = entry1("WPHX7861", "A value in a translated text may be null",
		"Read the value into a local with a default first, such as `{0}`, and write that local in the text");

	public static final FloatTranslationValue = entry1("WPHX7862", "A value in a translated text is a `Float`",
		"Format `{0}` as a `String` with the digits you want first, such as `final text = Std.string(Math.round({0} * 100) / 100);`, and write `$text`");

	public static final TranslationValueType = entry1("WPHX7863", "A value in a translated text is neither a `String` nor an `Int`",
		"Convert `{0}` to a `String` or an `Int` in a local first, and write that local in the text");

	public static final TranslatedSaveView = entry0("WPHX7864", "A static block's save view translates its text",
		"Make the text the default of a block attribute, and print that attribute in the save view");

	// WPHX79nn: the program that wphx test runs.
	public static final TestTypeNotClass = entry1("WPHX7901", "A test module's main type is not a class",
		"Declare `{0}` as a class with public static test functions");

	static function entry0(code:String, summary:String, fix:String):PluginError0 {
		final error = new PluginError0(code, summary, fix);
		all.push(error);
		return error;
	}

	static function entry1(code:String, summary:String, fix:String):PluginError1 {
		final error = new PluginError1(code, summary, fix);
		all.push(error);
		return error;
	}

	static function entry2(code:String, summary:String, fix:String):PluginError2 {
		final error = new PluginError2(code, summary, fix);
		all.push(error);
		return error;
	}
}
