package wordpresshx._internal;

/**
	Every compile-time error that the project API reports, with its stable
	code: one entry for each place in the API's source that reports an error.

	The codes are `WPHX7000` to `WPHX7999`, one hundred for each area:

	- `WPHX70nn`: `WordPress.plugin`, its options, and the plugin plan;
	- `WPHX71nn`: hooks;
	- `WPHX72nn`: REST routes;
	- `WPHX73nn`: settings pages;
	- `WPHX74nn`: blocks, and the root element of a dynamic block's markup;
	- `WPHX75nn`: loaders;
	- `WPHX76nn`: editor entries and browser code;
	- `WPHX77nn`: the markup package (server HXX);
	- `WPHX78nn`: activation, deactivation and uninstall (`7800`-`7849`),
	  and translations (`7850`-`7899`);
	- `WPHX79nn`: the program that `wphx test` runs.

	A code is never renumbered and never reused: authors, tools and AI agents
	search for it. A new error takes the next free code of its area, and its
	entry goes after the entry with the next lower code. When an error is no
	longer reported, its entry and its code go away, and the code stays
	unused. `packages/cli/scripts/plugin-error-codes.py` checks that the codes
	are unique and ascend, that each entry is reported from exactly one place,
	and that the table in the CLI README is the one printed from this list.
**/
final class PluginErrors {
	/** Every entry below, in order. */
	public static final all:Array<PluginError> = [];

	// WPHX70nn: WordPress.plugin, its options, and the plugin plan.
	public static final SecondPlugin = entry("WPHX7001", "A project declares WordPress.plugin more than once",
		"Remove this WordPress.plugin call and keep the one in the entry point class");

	public static final PluginOutsideWphx = entry("WPHX7002", "WordPress.plugin is compiled without the settings that wphx passes to Haxe",
		"Build the project with wphx build or wphx check instead of running haxe yourself");

	public static final InvalidProjectId = entry("WPHX7003", "The projectId in wordpress-hx.json cannot be a WordPress plugin slug",
		"Set projectId in wordpress-hx.json to lowercase words of letters and digits joined by hyphens, such as recipe-cards");

	public static final PluginOutsideEntryPoint = entry("WPHX7004", "WordPress.plugin is declared outside the project's entry point class",
		"Move the WordPress.plugin call into the entry point class, or set entryPoint in wordpress-hx.json to the class that declares it");

	public static final PlanHasExtraSettingsPages = entry("WPHX7005", "The plugin plan lists more settings pages than WordPress.plugin declares",
		"Remove the project macro or tool that rewrites the plugin plan, then build again");

	public static final RestNamespaceTwice = entry("WPHX7006", "WordPress.plugin sets restNamespace twice", "Remove one of the two restNamespace fields");

	public static final UnknownPluginOption = entry("WPHX7007", "WordPress.plugin has an option that does not exist",
		"Use one of the options name, description, version, author, license, updateUri, namespace, restNamespace, settings, hooks, routes, blocks, editor, onActivate, onDeactivate, onUninstall and keepDataOnUninstall, or remove it");

	public static final HeaderOptionNotLiteral = entry("WPHX7008", "A plugin header option of WordPress.plugin is not a string literal",
		"Write the value as a string literal in quotes, such as name: \"Recipe Cards\"");

	public static final UpdateUriNotHttps = entry("WPHX7009", "WordPress.plugin updateUri is not an https URI with a host",
		"Use an https URI with a host, such as https://updates.example.com/my-plugin/, or remove updateUri");

	public static final SettingsListedTwice = entry("WPHX7010", "WordPress.plugin lists settings twice", "Put every settings page in one settings array");

	public static final HooksListedTwice = entry("WPHX7011", "WordPress.plugin lists hooks twice", "Put every hook in one hooks array");

	public static final RoutesListedTwice = entry("WPHX7012", "WordPress.plugin lists routes twice", "Put every route in one routes array");

	public static final CoreRestNamespace = entry("WPHX7013", "The plugin's default REST namespace is one in which WordPress registers its own routes",
		"Set restNamespace in WordPress.plugin to a namespace unique to the plugin, such as its slug followed by -plugin/v1");

	public static final BlocksListedTwice = entry("WPHX7014", "WordPress.plugin lists blocks twice", "Put every block in one blocks array");

	public static final EditorListedTwice = entry("WPHX7015", "WordPress.plugin lists editor entries twice", "Put every editor entry in one editor array");

	public static final RestNamespaceWithoutRoutes = entry("WPHX7016", "WordPress.plugin sets restNamespace but declares no routes",
		"Remove restNamespace, or add the routes that belong in it");

	public static final PluginOptionsNotObject = entry("WPHX7017", "WordPress.plugin options are not an object literal",
		"Write the options in the call, as in WordPress.plugin({name: \"Recipe Cards\", hooks: [...]})");

	public static final PlanCheckOutsideWphx = entry("WPHX7018", "The plugin plan check runs without the values that wphx passes to it",
		"Run the check with wphx build or wphx check instead of running haxe yourself");

	public static final PlanCheckWithoutPlugin = entry("WPHX7019", "The entry point class declares no WordPress.plugin",
		"Declare the plugin with WordPress.plugin in the entry point class, or set entryPoint in wordpress-hx.json to the class that declares it");

	public static final PlanSettingsUnreadable = entry("WPHX7020", "wphx cannot read the settings pages that it wrote for the plugin plan check",
		"Report this to WordPressHx with the plugin plan, because it is a defect in wphx and not in the plugin");

	public static final PlanLacksSettingsPage = entry("WPHX7021", "The plugin plan lists fewer settings pages than WordPress.plugin declares",
		"Remove the project macro or tool that rewrites the plugin plan, then build again");

	public static final PlanChangedSettingsPage = entry("WPHX7022", "The plugin plan describes a settings page differently from the source",
		"Remove the project macro or tool that rewrites the plugin plan, then build again");

	public static final PlanLacksSetting = entry("WPHX7023", "The plugin plan lists fewer settings than the settings class declares",
		"Remove the project macro or tool that rewrites the plugin plan, then build again");

	public static final PlanChangedSetting = entry("WPHX7024", "The plugin plan describes a setting differently from the settings class",
		"Remove the project macro or tool that rewrites the plugin plan, then build again");

	public static final PlanChangedSanitize = entry("WPHX7025", "The plugin plan names a different sanitize method for a setting than the source",
		"Remove the project macro or tool that rewrites the plugin plan, then build again");

	public static final PlanHasExtraSettings = entry("WPHX7026", "The plugin plan lists more settings than the settings class declares",
		"Remove the project macro or tool that rewrites the plugin plan, then build again");

	public static final UnsafeHeaderValue = entry("WPHX7027", "A plugin header value of WordPress.plugin is empty, has a space at one end, or contains `*/`",
		"Give a value with no space at either end and without `*/`");

	public static final HeaderValueNotAscii = entry("WPHX7028", "A plugin header value of WordPress.plugin has characters other than printable ASCII",
		"Use only the characters from space to ~, so no accented letters, line breaks or tabs");

	public static final InvalidVersion = entry("WPHX7029", "WordPress.plugin version is not a semantic version",
		"Write the version as major.minor.patch, such as 1.2.0, with an optional suffix such as -beta.1");

	public static final InvalidPhpNamespace = entry("WPHX7030", "WordPress.plugin namespace is not a PHP namespace without a leading backslash",
		"Write capitalized PHP names joined by backslashes, such as RecipeCards or Acme\\RecipeCards, with no backslash at the start");

	public static final PluginNotRecorded = entry("WPHX7031", "WordPress.plugin finished without recording the plugin",
		"Report this to WordPressHx with the entry point class, because it is a defect in WordPressHx and not in the plugin");

	public static final MissingCompilerValue = entry("WPHX7032", "The compile lacks a value that wphx passes to Haxe",
		"Build the project with wphx build or wphx check instead of running haxe yourself");

	public static final MissingPluginValue = entry("WPHX7033", "WordPress.plugin has no value for a plugin header field",
		"Report this to WordPressHx with the WordPress.plugin call, because it is a defect in WordPressHx and not in the plugin");

	// WPHX74nn: blocks, and the root element of a dynamic block's markup.
	public static final BlockRootNotOneElement = entry("WPHX7401", "A dynamic block's render function returns something other than one element",
		"Return one element at the top of the markup, with text, other elements, `<if>`, `<for>` and calls of other markup functions inside it, or Markup.empty() to render nothing");

	// WPHX7800-7849: activation, deactivation and uninstall.
	public static final LifecycleOptionTwice = entry("WPHX7801", "WordPress.plugin sets a lifecycle option twice", "Remove one of the two fields");

	public static final KeepDataNotLiteral = entry("WPHX7802", "WordPress.plugin keepDataOnUninstall is not the literal true or false",
		"Write true or false itself, not a variable or an expression");

	public static final KeepDataWithoutSettings = entry("WPHX7803", "WordPress.plugin keepDataOnUninstall is set, but the plugin has no settings to keep",
		"Remove keepDataOnUninstall");

	public static final LifecycleInMarkupPackage = entry("WPHX7804", "A lifecycle callback is in the markup package",
		"Move the callback to a class outside the markup package");

	public static final LifecycleInEditorPackage = entry("WPHX7805", "A lifecycle callback is in the editor package",
		"Move the callback to a class outside the editor package");

	public static final LifecycleReturnsValue = entry("WPHX7806", "A lifecycle callback returns a value", "Make the callback return Void");

	public static final UninstallTakesParameters = entry("WPHX7807", "The onUninstall callback takes parameters", "Remove the callback's parameters");

	// WPHX7850-7899: translations.
	public static final TranslationInInitializer = entry("WPHX7851",
		"tr or trn runs in a field initializer or `__init__`, before WordPress may load translations",
		"Call tr or trn in a hook callback, route handler or render function instead");

	public static final TooManyTranslationValues = entry("WPHX7852", "A translated text holds more than four values",
		"Split the text into shorter texts, so that each holds at most four values");

	public static final PluralCountNotInt = entry("WPHX7853", "The count of trn is not an Int, or may be null", "Pass an Int that cannot be null as the count");

	public static final TranslationWithoutSlug = entry("WPHX7854", "tr or trn is compiled without the plugin's slug, its text domain",
		"Build the project with wphx build or wphx check instead of running haxe yourself");

	public static final TranslationOptionNotLiteral = entry("WPHX7855", "An option of tr or trn is not a non-empty string literal on one line",
		"Write the option as a non-empty string literal without line breaks");

	public static final TranslatorCommentEndsComment = entry("WPHX7856", "A comment for translators contains `*/`", "Remove `*/` from the comment");

	public static final UnknownTranslationOption = entry("WPHX7857", "tr or trn has an option that does not exist", "Use only the options context and comment");

	public static final TranslationOptionsNotObject = entry("WPHX7858", "The options of tr or trn are not an object literal",
		"Write the options as an object literal, such as {context: \"verb\"}");

	public static final TranslationTextNotLiteral = entry("WPHX7859", "A translated text is not a string literal",
		"Write the text as a string literal, with each value in it as $name");

	public static final TranslationComputedValue = entry("WPHX7860", "A translated text holds a value that is not a name or a chain of field reads",
		"Compute the value into a local variable first, and write that variable as $name");

	public static final TranslationControlCharacter = entry("WPHX7861", "A translated text contains a line break or another control character",
		"Remove the control character, or translate each line as its own text");

	public static final HandWrittenConversion = entry("WPHX7862", "A translated text contains a printf conversion such as %s",
		"Write the value as $name instead, and tr numbers the placeholders itself");

	public static final TranslationWithoutWords = entry("WPHX7863", "A translated text holds only values and no words",
		"Add the words around the values, or print the value without tr");

	public static final NullableTranslationValue = entry("WPHX7864", "A value in a translated text may be null",
		"Give a value whose type is not Null, such as a local variable with a default");

	public static final FloatTranslationValue = entry("WPHX7865", "A value in a translated text is a Float",
		"Format the Float as a String first, choosing its digits, and write that String as the value");

	public static final TranslationValueType = entry("WPHX7866", "A value in a translated text is neither a String nor an Int",
		"Convert the value to a String or an Int first");

	public static final TranslatedSaveView = entry("WPHX7867", "A static block's save view translates its text",
		"Store the text in a block attribute instead of translating it in the save view");

	// WPHX79nn: the program that wphx test runs.
	public static final NoTestClasses = entry("WPHX7901", "The test program was compiled without test classes",
		"Run the tests with wphx test, which finds the `*Test.hx` modules of the test roots");

	public static final TestTypeNotClass = entry("WPHX7902", "A test module declares its main type as something other than a class",
		"Declare a class named like its `*Test.hx` module, with public static test functions");

	static function entry(code:String, summary:String, fix:String):PluginError {
		final error = new PluginError(code, summary, fix);
		all.push(error);
		return error;
	}
}
