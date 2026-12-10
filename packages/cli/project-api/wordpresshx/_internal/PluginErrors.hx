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
	  things through placeholders such as `{option}`, does not restate the
	  problem, and gives an example to type where one helps;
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
		"Set `projectId` in `wordpress-hx.json` to `{slug}`");

	public static final PluginOutsideEntryPoint = entry1("WPHX7004", "`WordPress.plugin` is declared outside the project's entry point class",
		"Move this `WordPress.plugin` call into `{entryPoint}`");

	public static final PlanDiffers = entry0("WPHX7005", "The plugin plan differs from the `WordPress.plugin` declaration it was written from",
		"Remove any project macro or `#if` that changes `WordPress.plugin` between builds; if there is none, report it at " + ISSUES);

	public static final OptionTwice = entry1("WPHX7006", "A declaration sets one option twice", "Remove one of the two `{option}` fields");

	public static final UnknownOption = entry2("WPHX7007", "A declaration has an option that does not exist", "Rename `{option}` to {choice}, or remove it");

	public static final NotStringLiteral = entry1("WPHX7008", "A value that wphx reads while it builds is not a string literal",
		"Write it as a string literal in quotes, such as `{example}`");

	public static final UpdateUriNotHttps = entry1("WPHX7009", "`WordPress.plugin` `updateUri` is not an https address with a host",
		"Set `updateUri` to `{uri}`");

	public static final CoreRestNamespace = entry1("WPHX7010", "The plugin's default REST namespace is one in which WordPress registers its own routes",
		"Add `restNamespace: \"{namespace}\"` to `WordPress.plugin`");

	public static final RestNamespaceWithoutRoutes = entry0("WPHX7011", "`WordPress.plugin` sets `restNamespace` but declares no routes",
		"Remove `restNamespace`");

	public static final OptionsNotObject = entry1("WPHX7012", "The options of a declaration are not an object literal",
		"Write the options as an object literal in the call, such as `{example}`");

	public static final NotBuiltByWphx = entry0("WPHX7013", "The project is compiled without the values that wphx passes to Haxe",
		"Build the project with `wphx build`, `wphx check` or `wphx test` instead of running `haxe` yourself");

	public static final EntryPointWithoutPlugin = entry1("WPHX7014", "The project's entry point class declares no `WordPress.plugin`",
		"Declare the plugin in `{entryPoint}`, such as `public static final definition = WordPress.plugin();`");

	public static final WordPressHxDefect = entry0("WPHX7015", "A check inside WordPressHx failed, which is a defect in WordPressHx and not in the plugin",
		"Report this message at " + ISSUES);

	public static final UnsafeHeaderValue = entry1("WPHX7016", "A plugin header value is empty, has a space at one end, or contains `*/`",
		"Give `{field}` a non-empty value with no space at either end and without `*/`");

	public static final HeaderValueNotAscii = entry2("WPHX7017", "A plugin header value has a character outside printable ASCII",
		"Replace `{character}` in `{field}` with ASCII characters");

	public static final InvalidVersion = entry0("WPHX7018", "`WordPress.plugin` `version` is not a semantic version",
		"Set `version` to a version such as `1.0.0` or `1.0.0-beta.1`");

	public static final InvalidPhpNamespace = entry1("WPHX7019", "`WordPress.plugin` `namespace` is not a PHP namespace", "Set `namespace` to `{namespace}`");

	public static final CallbackInMarkupPackage = entry2("WPHX7020", "Server code is in the markup package", "Move `{code}` out of `{markup}`");

	public static final CallbackInEditorPackage = entry2("WPHX7021", "Server code is in the editor package", "Move `{code}` out of `{editor}`");

	public static final IgnoredResult = entry1("WPHX7022", "A callback returns a value that WordPress ignores",
		"Change the return type of `{callback}` to `Void`");

	public static final ListNotArrayLiteral = entry2("WPHX7023", "An option that lists declarations, such as `hooks`, is not an array literal",
		"Write `{option}` as an array literal in the call, such as `{example}`");

	public static final ListEntryNotDeclaration = entry1("WPHX7024", "An entry of an option that lists declarations is not one declaration call",
		"Write the entry as one call, such as `{example}`");

	public static final DeclarationOutsideList = entry2("WPHX7025", "A declaration call is outside the `WordPress.plugin` option that lists it",
		"Move this `{call}` call into the `{option}` array of `WordPress.plugin`");

	public static final CallbackNotStaticMethod = entry0("WPHX7026",
		"A callback is an anonymous function, a variable, a method of an `extern` class or another expression instead of a named static method",
		"Declare the callback as a named `public static function` and pass its name");

	public static final CallbackNotPublic = entry1("WPHX7027", "A callback is not `public`", "Declare it as `public static function {name}`");

	public static final CallbackModifier = entry2("WPHX7028",
		"A callback, or its class, has a modifier, such as `inline`, `private` or `@:native`, that keeps the generated PHP from calling it by its name",
		"Remove `{modifier}` from the declaration of `{declaration}`");

	public static final CallbackClassNotMain = entry2("WPHX7029",
		"A callback is in a class that is not the main class of its module, the class named after its file",
		"Move the class `{class}` into its own file, `{file}`");

	public static final CallbackTypeParameters = entry1("WPHX7030", "A callback, or its class, has type parameters",
		"Remove the type parameters from `{declaration}`");

	public static final MethodNameTaken = entry1("WPHX7031",
		"A callback has the name of a method that the generated PHP declares itself, in any letter case, or a name that starts with `__`", "Rename `{method}`");

	public static final SameMethodName = entry1("WPHX7032",
		"Two different callbacks have one name in any letter case, and the generated PHP needs a method of that name for each", "Rename `{method}`");

	public static final TooManyParameters = entry2("WPHX7033", "A callback takes more parameters than WordPress passes it",
		"Remove {parameters} from `{callback}`");

	public static final OptionalParameter = entry1("WPHX7034", "A callback parameter that the generated PHP always passes is optional",
		"Remove the `?` or the default value of `{parameter}`");

	public static final SuperglobalParameter = entry2("WPHX7035",
		"A callback parameter has the name of a PHP superglobal, which PHP does not allow as a parameter name", "Rename `{parameter}`, such as to `{name}`");

	public static final ParameterTypeDiffers = entry2("WPHX7036", "A callback parameter has another type than the value that WordPress passes in its place",
		"Change the type of `{parameter}` to `{type}`");

	public static final MarkupOutsidePackage = entry2("WPHX7037", "A callback that returns `ServerMarkup` is outside the markup package",
		"Move `{callback}` into `{markup}`");

	public static final MarkupParameter = entry0("WPHX7038",
		"A value that WordPress or another plugin passes in has the type `ServerMarkup`, which would trust unescaped HTML",
		"Change `ServerMarkup` to `String`");

	public static final NullableValue = entry2("WPHX7039",
		"A callback parameter or result is nullable where WordPress passes or takes a value that is never null", "Change `{type}` to `{inner}`");

	public static final TypeNotKnown = entry1("WPHX7040", "A callback's parameter or return type is not written, and Haxe has not inferred it yet",
		"Write the parameter types and the return type of `{callback}`");

	public static final UnsupportedValueType = entry2("WPHX7041",
		"A value that WordPress passes to a callback, or takes back from it, has a type that the generated PHP cannot pass", "Change `{type}` to {choices}");

	public static final EnumAbstractUnderlyingType = entry1("WPHX7042",
		"An enum abstract in a route's answer or a loader's result is over another type than `String` or `Int`",
		"Change the underlying type of `{abstract}` to `String` or `Int`");

	public static final EnumAbstractFromUnderlying = entry2("WPHX7043",
		"An enum abstract in a route's answer or a loader's result converts `from` another type, so it can hold a value that is none of its constants",
		"Remove `from {type}` from `{abstract}`");

	public static final EnumConstantNotLiteral = entry2("WPHX7044",
		"An enum abstract in a route's answer or a loader's result has a constant whose value is not a literal",
		"Write the value of `{constant}` as a literal, such as `{example}`");

	public static final EnumAbstractWithoutConstants = entry1("WPHX7045", "An enum abstract in a route's answer or a loader's result has no constants",
		"Add a constant to `{abstract}`");

	public static final EmptyRecord = entry0("WPHX7046", "A record in a route's answer or a loader's result has no fields", "Add a field to the record");

	public static final OptionalField = entry1("WPHX7047", "A record in a route's answer or a loader's result has an optional field",
		"Remove the `?` or `@:optional` of `{field}`");

	public static final FieldNotPlain = entry1("WPHX7048", "A record in a route's answer or a loader's result has a property or a method",
		"Declare `{field}` as a plain `var` or `final` field");

	public static final TypeContainsItself = entry1("WPHX7049",
		"A route's answer or a loader's result has a type that contains itself, directly or through a generic typedef that grows at each level",
		"Return a flat `Array` whose items name their parent by ID, instead of nesting `{type}` in itself");

	// WPHX71nn: hooks.
	public static final HookOtherKind = entry2("WPHX7101",
		"A hook is registered or declared as an action when it is a filter, or as a filter when it is an action", "Replace `{used}` with `{other}`");

	public static final DuplicateRegistration = entry1("WPHX7102", "One callback is registered twice on one hook at one priority",
		"Remove this registration of `{callback}`");

	public static final PriorityNotConstant = entry1("WPHX7103", "A hook priority is not an `Int` literal or a `Priority` constant",
		"Replace `{priority}` with an `Int` literal or a `Priority` constant, such as `20` or `Priority.Late`");

	public static final NotHookReference = entry2("WPHX7104", "A hook registration names its hook with something other than a hook field, such as a string",
		"Replace `{hook}` with {reference}");

	public static final HookFieldNotDeclared = entry2("WPHX7105",
		"A hook field is not initialized with `Hook.declareAction` or `Hook.declareFilter` and a literal hook name",
		"Initialize `{field}` with a declaration that names the hook in quotes, such as `{example}`");

	public static final DeclarationWithoutContract = entry1("WPHX7106",
		"`Hook.declareAction` or `Hook.declareFilter` initializes a field whose type does not give the hook's contract",
		"Give the field the hook's contract as its type, such as `{example}`");

	public static final InvalidHookName = entry1("WPHX7107", "A declared hook name is empty or has a character other than a lowercase letter, a digit or `_`",
		"Rename the hook to `{name}`");

	public static final HookNotDeclarable = entry1("WPHX7108",
		"A declared hook is one that `_doing_it_wrong()` fires, or a WordPress filter whose value is never a `String`, `Int` or `Bool`",
		"Remove this declaration of `{hook}`");

	public static final ReviewedHookDeclared = entry1("WPHX7109", "A declared hook already has a reviewed contract in `Hooks`",
		"Use `{field}` in place of this declaration");

	public static final HookDeclaredTwice = entry2("WPHX7110", "Two fields declare one hook", "Register this callback on `{first}` instead of `{second}`");

	public static final ContractNotFunction = entry1("WPHX7111", "A hook contract is not a function type",
		"Write the contract as a function type, such as `{example}`");

	public static final ContractArgumentUnnamed = entry1("WPHX7112", "An argument of a hook contract has no name",
		"Name each argument of the contract, such as `{example}`");

	public static final ContractArgumentTwice = entry1("WPHX7113", "A hook contract has two arguments with one name",
		"Rename one of the two `{argument}` arguments");

	public static final ContractArgumentOptional = entry1("WPHX7114", "An argument of a hook contract is optional",
		"Remove `{argument}` and the arguments after it from the contract");

	public static final FilterContractWithoutValue = entry1("WPHX7115", "A filter's contract takes no arguments, so it has no filtered value",
		"Add the filtered value as the first argument, such as `{example}`");

	public static final ContractResultType = entry1("WPHX7116",
		"A filter's contract returns another type than its first argument, or an action's contract returns a value",
		"Change the result of the contract to `{type}`");

	public static final FilteredValueMissing = entry2("WPHX7117", "A filter callback does not take the filtered value as its first parameter",
		"Add `{parameter}` as the first parameter of `{callback}`");

	public static final FilterResultType = entry2("WPHX7118", "A filter callback returns another type than the value it filters",
		"Change the return type of `{callback}` to `{type}`");

	public static final ReplacesCoreContract = entry1("WPHX7119", "A declaration replaces the contract that `CoreHooks` gives a WordPress hook",
		"Use `{field}` in place of this declaration if its contract fits the plugin");

	public static final UncheckedCoreHook = entry1("WPHX7120",
		"A declared WordPress hook has no contract in `CoreHooks`, because WordPress passes it values of other types than it documents",
		"Check that this contract fits every call of `{hook}`");

	// WPHX72nn: REST routes.
	public static final RouteArgumentsObject = entry1("WPHX7201", "`Rest.get` is given one object in place of its path, permission and handler",
		"Pass the path, the permission and the handler as three arguments, such as `{example}`");

	public static final RouteWithoutPermission = entry1("WPHX7202", "A route declares no permission, which WordPress requires of every route",
		"Pass `Public` or `UserCan` as the second argument, such as `{example}`");

	public static final RouteWithoutHandler = entry1("WPHX7203", "A route declares no handler",
		"Pass the public static method that serves the route as the third argument, such as `{example}`");

	public static final RoutePathSyntax = entry1("WPHX7204",
		"A route path is not a `/` followed by literal text and values in braces, such as `{id}` or `{name:pattern}`",
		"Write the path as a `/` followed by literal text and values in braces, such as `{example}`");

	public static final PathValueTwice = entry1("WPHX7205", "A route path names one value twice", "Rename one of the two `{value}` values");

	public static final PatternNamesGroup = entry2("WPHX7206", "A value's own pattern in a route path names a group, but the value is itself the group",
		"Write `{group}` as `(?:` in the pattern of `{value}`");

	public static final PatternUnbalanced = entry1("WPHX7207",
		"A value's own pattern in a route path closes a group that it did not open, or leaves a group or a character class open",
		"Balance the brackets in the pattern of `{value}`, escaping a literal one such as `\\)`");

	public static final PatternRefused = entry1("WPHX7208",
		"A value's own pattern in a route path uses something that WordPress cannot match as one value, or PHP's PCRE refuses it",
		"Rewrite the pattern in `{path}` with characters, escapes such as `\\xHH`, classes such as `[a-z-]`, `(?:...)` groups and quantifiers");

	public static final DuplicateRoute = entry0("WPHX7209", "Two routes match the same requests, and WordPress calls only the first",
		"Remove this route, or give it a path that the route above does not match");

	public static final UnreachableRoute = entry2("WPHX7210",
		"A route above another matches every request that the other matches, so WordPress never calls the other", "Declare `{route}` before `{other}`");

	public static final PhpNotRunnable = entry0("WPHX7211",
		"`php`, which the build runs to compile each route's own pattern as WordPress does, did not start or failed", "Put `php` 7.4 or later on the `PATH`");

	public static final InvalidRestNamespace = entry1("WPHX7212",
		"`restNamespace` is not lowercase words joined by hyphens, a `/` and a version such as `v1`", "Set `restNamespace` to `{namespace}`");

	public static final RestNamespaceTaken = entry1("WPHX7213", "`restNamespace` is a namespace in which WordPress registers its own routes",
		"Set `restNamespace` to `{namespace}`");

	public static final PermissionNotInPlace = entry1("WPHX7214",
		"A route's permission is not `Public`, or `UserCan` with a `Capability` constant or a `Capability.custom` call, written in the `Rest.get` call",
		"Write the permission and its capability in the `Rest.get` call, such as `{example}`");

	public static final InvalidCapabilityName = entry1("WPHX7215",
		"A capability name is not lowercase letters, digits and underscores that start with a letter", "Rename the capability to `{name}`");

	public static final CapabilityRefused = entry1("WPHX7216",
		"A route's capability is one that every user has, that no user has, or that WordPress checks for one object", "Change the permission to {permission}");

	public static final PathValueWithoutParameter = entry2("WPHX7217", "A route path names a value that its handler takes no parameter for",
		"Add the parameter `{parameter}` to `{handler}`");

	public static final ParameterNotInPath = entry2("WPHX7218", "A route handler takes a parameter, before its settings, that its path does not name",
		"Add `{value}` to the path, such as `{path}`, or remove the parameter");

	public static final ParameterNameTaken = entry2("WPHX7219",
		"A route handler parameter has the name of a variable that the generated PHP of the route uses",
		"Rename `{parameter}` and its path value, such as to `{name}`");

	public static final ResultNotRecordOrArray = entry2("WPHX7220",
		"A route handler returns something other than a record or an `Array`, which WordPress sends as a JSON object or array",
		"Change the return type of `{handler}` to a record, such as `{example}`");

	public static final SettingsInAnswer = entry1("WPHX7221", "A route's answer holds a settings object, which the route would send to anyone it answers",
		"Replace `{field}` with fields that hold only the settings the route needs");

	// WPHX74nn: blocks, and the root element of a dynamic block's markup.
	public static final BlockRootNotOneElement = entry0("WPHX7401", "A dynamic block's render function returns something other than one element",
		"Wrap what this `return` gives in one element, such as `<section>...</section>`, or return `Markup.empty()` to render nothing");

	// WPHX7800-7849: activation, deactivation and uninstall.
	public static final KeepDataNotLiteral = entry0("WPHX7801", "`keepDataOnUninstall` is not the literal `true` or `false`",
		"Write `keepDataOnUninstall: true` or `keepDataOnUninstall: false`");

	public static final KeepDataWithoutSettings = entry0("WPHX7802", "`keepDataOnUninstall` is set, but the plugin has no settings to keep",
		"Remove `keepDataOnUninstall`");

	public static final UninstallTakesParameters = entry1("WPHX7803", "The `onUninstall` callback takes parameters", "Remove the parameters of `{callback}`");

	// WPHX7850-7899: translations.
	public static final TranslationInInitializer = entry1("WPHX7851", "`tr` or `trn` runs where a class loads, before WordPress may load translations",
		"Move the `{function}` call into a hook callback, route handler or render function");

	public static final TooManyTranslationValues = entry0("WPHX7852", "A translated text holds more values than `tr` takes", "Split the text into two texts");

	public static final PluralCountType = entry0("WPHX7853", "The count of `trn` is not an `Int`", "Pass an `Int` as the count, such as `items.length`");

	public static final NullablePluralCount = entry1("WPHX7854", "The count of `trn` may be null", "Pass `{count} ?? 0` as the count");

	public static final TranslationOptionText = entry1("WPHX7855", "An option of `tr` or `trn` is empty or has a line break",
		"Write the option as one line of text, such as `{example}`");

	public static final TranslatorCommentEndsComment = entry0("WPHX7856", "A comment for translators contains `*/`", "Remove `*/` from the comment");

	public static final TranslationComputedValue = entry1("WPHX7857", "A translated text holds a value that is not a name or a field read",
		"Assign `{value}` to a local first, such as `final value = {value};`, and write `$value` in the text");

	public static final TranslationControlCharacter = entry1("WPHX7858", "A translated text contains a line break or another control character",
		"Remove `{character}` from the text; translate each line as its own text");

	public static final HandWrittenConversion = entry1("WPHX7859", "A translated text contains a `printf` conversion such as `%s`",
		"Replace `{conversion}` with a value written as `$name`");

	public static final TranslationWithoutWords = entry1("WPHX7860", "A translated text holds only values and no words",
		"Print the value without `{function}`");

	public static final NullableTranslationValue = entry1("WPHX7861", "A value in a translated text may be null",
		"Read the value into a local with a default first, such as `{example}`, and write that local in the text");

	public static final FloatTranslationValue = entry1("WPHX7862", "A value in a translated text is a `Float`",
		"Format `{value}` as a `String` first, such as `final text = Std.string(Math.round({value} * 100) / 100);`, and write `$text`");

	public static final TranslationValueType = entry1("WPHX7863", "A value in a translated text is neither a `String` nor an `Int`",
		"Convert `{value}` to a `String` or an `Int` in a local first, and write that local in the text");

	public static final TranslatedSaveView = entry0("WPHX7864", "A static block's save view translates its text",
		"Make the text the default of a block attribute, and print that attribute in the save view");

	// WPHX79nn: the program that wphx test runs.
	public static final TestTypeNotClass = entry1("WPHX7901", "A test module's main type is not a class",
		"Declare `{module}` as a class with public static test functions");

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
