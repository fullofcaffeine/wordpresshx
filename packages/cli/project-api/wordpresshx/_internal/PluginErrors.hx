package wordpresshx._internal;

import wordpresshx._internal.PluginError.PluginError0;
import wordpresshx._internal.PluginError.PluginError1;
import wordpresshx._internal.PluginError.PluginError2;

/**
	Every mistake that the project API refuses at compile time, with its
	stable code. One entry is one mistake; several places may report it,
	each naming what the author wrote.

	The codes are `WPHX7000` to `WPHX8099`, one hundred for each area:

	- `WPHX70nn`: `WordPress.plugin` and its options, and the rules that every
	  declaration shares (options, literals, callbacks, the plugin plan);
	- `WPHX71nn`: hooks;
	- `WPHX72nn`: REST routes;
	- `WPHX73nn`: settings pages (`7300`-`7349`), admin notices
	  (`7350`-`7379`), and admin pages (`7380`-`7399`);
	- `WPHX74nn`: blocks, and the root element of a dynamic block's markup;
	- `WPHX75nn`: loaders;
	- `WPHX76nn`: editor entries and browser code;
	- `WPHX77nn`: the markup package;
	- `WPHX78nn`: activation, deactivation and uninstall (`7800`-`7849`),
	  and translations (`7850`-`7899`);
	- `WPHX79nn`: the program that `wphx test` runs (`7900`-`7919`), and
	  post types and their post meta (`7920`-`7999`);
	- `WPHX80nn`: `WordPress.theme`, its templates and their records.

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

	public static final PlanDiffers = entry0("WPHX7005",
		"The plugin plan differs from the `WordPress.plugin` declaration, or the functions it names, that the plan was written from",
		"Remove any project macro or `#if` that changes `WordPress.plugin` or the functions it names between builds; if there is none, report it at " + ISSUES);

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
		"A callback, its class, a settings class or an enum abstract in post meta or a block attribute has a modifier, such as `inline`, `private` or `@:native`, that keeps the generated code from using it by its name",
		"Remove `{modifier}` from the declaration of `{declaration}`");

	public static final CallbackClassNotMain = entry2("WPHX7029",
		"The class of a callback, or a settings class, is not the main class of its module, the class named after its file",
		"Move the class `{class}` into its own file, `{file}`");

	public static final CallbackTypeParameters = entry1("WPHX7030", "A callback, or its class, has type parameters",
		"Remove the type parameters from `{declaration}`");

	public static final MethodNameTaken = entry2("WPHX7031",
		"A callback has the name of a method that the generated PHP declares itself, in any letter case, or a name that starts with `__`",
		"Rename `{method}`, such as to `{name}`");

	public static final SameMethodName = entry2("WPHX7032",
		"Two different callbacks have one name in any letter case, and the generated PHP needs a method of that name for each",
		"Rename `{method}`, such as to `{name}`");

	public static final TooManyParameters = entry2("WPHX7033", "A callback takes more parameters than WordPress passes it",
		"Remove {parameters} from `{callback}`");

	public static final OptionalParameter = entry1("WPHX7034", "A callback parameter that the generated PHP always passes is optional",
		"Remove the `?` or the default value of `{parameter}`");

	public static final SuperglobalParameter = entry2("WPHX7035",
		"A callback parameter or a block attribute has the name of a PHP superglobal, which the generated PHP cannot use as a variable name",
		"Rename `{parameter}`, such as to `{name}`");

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
		"An enum abstract in a route's answer, a loader's result, post meta or a block attribute converts `from` another type, so it can hold a value that is none of its constants",
		"Remove `from {type}` from `{abstract}`");

	public static final EnumConstantNotLiteral = entry2("WPHX7044",
		"An enum abstract in a route's answer, a loader's result, post meta or a block attribute has a constant whose value is not a literal, or one in post meta or a block attribute has a constant without a value",
		"Write the value of `{constant}` as a literal, such as `{example}`");

	public static final EnumAbstractWithoutConstants = entry1("WPHX7045",
		"An enum abstract in a route's answer, a loader's result, post meta or a block attribute has no constants", "Add a constant to `{abstract}`");

	public static final EmptyRecord = entry0("WPHX7046", "A record in a route's answer or body, or in a loader's result, has no fields",
		"Add a field to the record");

	public static final OptionalField = entry1("WPHX7047",
		"A record in a route's answer or a loader's result, or a record nested in a route's body, has an optional field",
		"Remove the `?` or `@:optional` of `{field}`");

	public static final FieldNotPlain = entry1("WPHX7048", "A record in a route's answer or a loader's result has a property or a method",
		"Declare `{field}` as a plain `var` or `final` field");

	public static final TypeContainsItself = entry1("WPHX7049",
		"A route's answer or body, or a loader's result, has a type that contains itself, directly or through a generic typedef that grows at each level",
		"Use a flat `Array` whose items name their parent by ID, instead of nesting `{type}` in itself");

	public static final NotAClass = entry1("WPHX7050",
		"A declaration or link that takes a class, such as `SettingsPage.of`, `PostTypes.of` or `SettingsPage.url`, is given something other than the name of a class",
		"Pass the class by its name, such as `{example}`");

	public static final RecordClassForm = entry1("WPHX7051",
		"A settings class, a block's attributes or context class, or a post type class is not declared as a `@:structInit final class`",
		"Declare it as `@:structInit final class {name}`");

	public static final RecordClassParent = entry2("WPHX7052",
		"A settings class, a block's attributes or context class, or a post type class extends a class, implements an interface or has type parameters",
		"Remove `{clause}` from `{class}`");

	public static final RecordClassMember = entry1("WPHX7053",
		"A settings class, a block's attributes or context class, a post type class or a form class has a method or a static member",
		"Move `{member}` to another class");

	public static final RecordClassEmpty = entry2("WPHX7054", "A settings class, a block's attributes or context class or a form class has no fields",
		"Add a field to `{class}`, such as `{example}`");

	public static final RecordFieldNotPublicFinal = entry1("WPHX7055",
		"A field of a settings class, a block's attributes or context class, or a post type class is not `public final`",
		"Declare it as `public final {field}`");

	public static final RecordFieldType = entry2("WPHX7056",
		"A field of a settings class, a block's attributes or context class, or a post type class has a type that its setting, attribute, context value or post meta cannot hold",
		"Give `{field}` the type {choices}");

	public static final RecordFieldWithoutDefault = entry1("WPHX7057",
		"A field of a settings class, a block's attributes or context class, or a post type class has no default",
		"Write its default as the initializer, such as `{example}`");

	public static final RecordDefaultNotConstant = entry2("WPHX7058",
		"The default of a field of a settings class, a block's attributes or context class, or a post type class is not a literal or an inline constant",
		"Write the default of `{field}` as a literal, such as `{example}`");

	public static final MarkupResultType = entry1("WPHX7059",
		"A render function, a settings page intro or an admin notice's message function in the markup package returns another type than exactly `ServerMarkup`",
		"Change the return type of `{function}` to `ServerMarkup`");

	public static final OptionMissing = entry2("WPHX7060",
		"A declaration leaves out a required option, such as `edit` for a block or `title` for a sidebar. A meta panel can use its post type's singular label",
		"Add `{option}` to the options, such as `{example}`");

	public static final OutsideSourceRoots = entry2("WPHX7061",
		"A callback or a settings class is declared outside the project's source roots, which wphx compiles and packages",
		"Use a function or class declared under `{root}` in place of `{declaration}`");

	public static final DeclarationWithoutArguments = entry1("WPHX7062",
		"A declaration, such as `Hook.filter` or `Blocks.dynamicBlock`, is called without arguments", "Complete the call, such as `{example}`");

	public static final OptionsLeftOut = entry1("WPHX7063",
		"A block, sidebar or other declaration with required options is called without them. `Editor.metaPanel` takes its post type alone",
		"Pass the options as an object literal, such as `{example}`");

	public static final PathLetterCase = entry1("WPHX7064",
		"A path from the project root names a file of the project with other letter case than the file's name on disk, which a build on Linux does not find",
		"Write `\"{path}\"`");

	public static final ClosedSetWordTwice = entry2("WPHX7065",
		"Two constants of an enum abstract in post meta or a block attribute have one value, or values that differ only in letter case",
		"Give `{constant}` another word than `{other}`, or remove it");

	public static final ClosedSetWordNotAscii = entry2("WPHX7066",
		"A constant of an enum abstract in post meta or a block attribute has a character outside printable ASCII in its value",
		"Replace `{character}` in the value of `{constant}` with printable ASCII; its `@:label` is ASCII too, and a translation of the label gives the text with `{character}`");

	public static final ClosedSetWordSpace = entry2("WPHX7067",
		"A constant of an enum abstract in post meta or a block attribute has a value that starts or ends with a space",
		"Write the value of `{constant}` as `\"{word}\"`");

	public static final ExternPhpFile = entry1("WPHX7068", "An entry of `externPhp` is not the path of a `.php` file, written from the project root",
		"Write the path from the project root to a PHP file that declares the functions or classes that your externs name, such as `\"{example}\"`");

	// WPHX71nn: hooks.
	public static final HookOtherKind = entry2("WPHX7101",
		"A hook is registered or declared as an action when it is a filter, or as a filter when it is an action", "Replace `{used}` with `{other}`");

	public static final DuplicateRegistration = entry1("WPHX7102", "One callback is registered twice on one hook at one priority",
		"Remove this registration of `{callback}`");

	public static final PriorityNotConstant = entry1("WPHX7103", "A hook priority is not an `Int` literal or a `Priority` constant",
		"Replace `{priority}` with an `Int` literal or a `Priority` constant, such as `20` or `Priority.Late`");

	public static final NotHookReference = entry2("WPHX7104",
		"A hook is registered or fired by something other than a hook field, such as a string or a local variable", "Replace `{hook}` with {reference}");

	public static final HookFieldNotDeclared = entry2("WPHX7105",
		"A hook field is not initialized with `Hook.declareAction` or `Hook.declareFilter` and a literal hook name",
		"Initialize `{field}` with a declaration that names the hook in quotes, such as `{example}`");

	public static final DeclarationWithoutContract = entry1("WPHX7106",
		"`Hook.declareAction` or `Hook.declareFilter` initializes a field whose type does not give the hook's contract",
		"Give the field the hook's contract as its type, such as `{example}`");

	public static final InvalidHookName = entry1("WPHX7107",
		"The name of a hook of the plugin is empty, has a character other than a lowercase letter, a digit, `_`, `/`, `-` or `.`, or has a `/`, `-` or `.` that is not between two of the others",
		"Rename the hook to `{name}`");

	public static final HookNotDeclarable = entry1("WPHX7108",
		"A declared hook is one that `_doing_it_wrong()` fires, a WordPress filter whose value is never a `String`, `Int` or `Bool`, or a WordPress hook with a `/`, `-` or `.` in its name",
		"Remove this declaration of `{hook}`");

	public static final ReviewedHookDeclared = entry1("WPHX7109", "A declared hook already has a contract in `Hooks`",
		"Use `{field}` in place of this declaration");

	public static final HookDeclaredTwice = entry2("WPHX7110", "Two fields declare one hook", "Use `{first}` instead of `{second}`");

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

	public static final HookWithoutCallback = entry1("WPHX7121", "A hook registration names no callback",
		"Pass the public static method that WordPress calls as the second argument, such as `{example}`");

	public static final CallbackArgumentsDiffer = entry2("WPHX7122",
		"A callback is registered on two hooks that pass its parameters from different places, or on `PostTypes.afterSave` and another hook, post type or lifecycle option, and the generated plugin calls each method in one way",
		"Register a second method on `{hook}`, such as {method}");

	public static final FlagNamedOpposite = entry2("WPHX7123",
		"A callback of `PostTypes.saved` or `PostTypes.afterSave` names its flag `creating`, or one of `PostTypes.restSaved` names it `update`, the flag of the other actions, which means the opposite",
		"Rename `{name}` to {flag}");

	public static final FiredArguments = entry1("WPHX7124", "A hook is fired with fewer or more arguments than its contract lists",
		"Pass the arguments of the contract, `{arguments}`");

	public static final ForeignHookFired = entry1("WPHX7125",
		"The plugin fires a hook that is not its own: one of WordPress, or one whose name does not start with the plugin's slug",
		"Declare a hook of the plugin {way}");

	public static final HookFiredInEditor = entry0("WPHX7126", "Code in the editor package fires a hook, but that code runs in the browser",
		"Fire the hook in server code, such as the handler of a route that the editor code calls");

	public static final HookPostFired = entry2("WPHX7127", "The contract of a hook that the plugin fires has a `HookPost`, which only a callback receives",
		"Change `{argument}` in the contract of `{hook}` to an `Int`, and pass the post's ID");

	public static final HookPostInMarkup = entry2("WPHX7128", "A callback that returns `ServerMarkup` takes a `HookPost`",
		"Remove the parameter `{parameter}` from `{callback}`");

	public static final OtherHookName = entry1("WPHX7129",
		"A declared hook of another plugin has a name with a character that a declaration cannot have yet, such as a capital letter or `=`",
		"Remove this declaration of `{hook}`, because another name would never fire");

	// WPHX72nn: REST routes.
	public static final RouteArgumentsObject = entry1("WPHX7201",
		"A route call, such as `Rest.get`, is given one object in place of its path, permission and handler",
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

	public static final DuplicateRoute = entry0("WPHX7209", "Two routes with the same method match the same requests, and WordPress calls only the first",
		"Remove this route, or give it a method or a path that the route above does not match");

	public static final UnreachableRoute = entry2("WPHX7210",
		"A route that WordPress checks before another with the same method matches every request that the other matches, so WordPress never calls the other",
		"Declare `{route}` before `{other}`");

	public static final PhpNotRunnable = entry0("WPHX7211",
		"`php`, which the build runs to compile each route's own pattern as WordPress does, did not start or failed", "Put `php` 7.4 or later on the `PATH`");

	public static final InvalidRestNamespace = entry1("WPHX7212",
		"`restNamespace` is not lowercase words joined by hyphens, a `/` and a version such as `v1`", "Set `restNamespace` to `{namespace}`");

	public static final RestNamespaceTaken = entry1("WPHX7213", "`restNamespace` is a namespace in which WordPress registers its own routes",
		"Set `restNamespace` to `{namespace}`");

	public static final PermissionNotInPlace = entry1("WPHX7214",
		"A route's permission is not `Public`, or `UserCan` with a `Capability` constant or a `Capability.custom` call, written in the route call",
		"Write the permission and its capability in the route call, such as `{example}`");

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

	public static final BodyOnReadRoute = entry0("WPHX7222", "The handler of a `GET` route takes a JSON `body`, which a `GET` request does not send",
		"Declare the route with `Rest.post`, or another write call");

	public static final BodyNotRecord = entry2("WPHX7223", "A route handler's `body` is not a record, which the JSON object of the request fills",
		"Change the type of `body` in `{handler}` to a record of the fields that the request sends, such as `{example}`");

	public static final RecordParameterName = entry2("WPHX7224",
		"A route handler takes a record parameter that is not named `body` or `query`, the names that receive the JSON body and the query string",
		"Rename `{parameter}` to `{name}`");

	public static final BodyBeforePathValue = entry1("WPHX7225", "A route handler takes its `body` before a path value", "Move `body` after `{value}`");

	public static final BodyFieldNamedLikePathValue = entry1("WPHX7226",
		"A field of a route's JSON body has the name of a path value, so WordPress checks it against the path value's schema",
		"Rename the field `{field}` of the body record");

	public static final RecordBesideBody = entry1("WPHX7227",
		"A write route's handler takes a record parameter beside `body`, but a request sends one JSON body",
		"Move the fields of `{parameter}` into the record of `body`");

	public static final PathValueNamedRecord = entry2("WPHX7228",
		"A route's path has a value named `body` or `query`, a name that receives the JSON body or the query string, and its handler takes a record parameter",
		"Rename the path value `{value}` and its parameter, such as to `{name}`");

	public static final EmptyRecordParameter = entry1("WPHX7229", "A route handler's `body` or `query` is a record without fields",
		"Remove `{parameter}`, or add a field to its record");

	public static final QueryNotRecord = entry2("WPHX7230", "A route handler's `query` is not a record, whose fields the query string fills",
		"Change the type of `query` in `{handler}` to a record of the values that the query string sends, such as `{example}`");

	public static final QueryValueType = entry1("WPHX7231",
		"A field of a route's `query` has a type that WordPressHx does not read from a query string yet, such as a list or a `Float`",
		"Change `{field}` to a `String`, `Int`, `Bool` or enum abstract; for a list, take one `String` such as `?{field}=1,2` and split it in the handler");

	public static final QueryFieldNamedLikePathValue = entry2("WPHX7232",
		"A field of a route's `query` has the name of a path value, and WordPress checks both values of that name against one schema",
		"Rename the field `{field}` of the query record, such as to `{name}`");

	public static final QueryFieldNamedLikeBodyField = entry1("WPHX7233",
		"A field of a route's `query` has the name of a field of its JSON body, so WordPress checks the body field against the query value's schema",
		"Rename the field `{field}` of the query record or of the body record");

	public static final QueryFieldReserved = entry2("WPHX7234", "A field of a route's `query` has a name that WordPress reads from the query string itself",
		"Rename the field `{field}`, such as to `{name}`");

	public static final QueryDefaultInvalid = entry2("WPHX7235",
		"The `@:default` of a field of a route's `query` is not one value of the field's type, written as a literal or, for an enum abstract, as the name of a constant",
		"Write the default of `{field}` as one value of its type, such as `{example}`");

	public static final QueryDefaultOptional = entry1("WPHX7236",
		"A field of a route's `query` has a `@:default` and is optional, but the handler reads its default whenever the request leaves it out",
		"Remove the `?` of `{field}`, or remove its `@:default` to read null");

	public static final QueryOutOfOrder = entry1("WPHX7237", "A route handler takes its `query` before a path value or after its `body`",
		"Move `query` {place}");

	public static final RecordBesideQuery = entry1("WPHX7238", "A route handler takes a record parameter beside `query`, but a request has one query string",
		"Move the fields of `{parameter}` into the record of `query`");

	public static final BodyFieldDefault = entry1("WPHX7239",
		"A field of a route's JSON body has a `@:default`, or `@default` without the colon, which only a field of its `query` takes",
		"Remove the default of `{field}`");

	public static final QueryDefaultWithoutColon = entry1("WPHX7240",
		"A field of a route's `query` has `@default` metadata without the colon of `@:default`, which WordPressHx does not read, so the field stays required",
		"Write `{metadata}`");

	public static final CustomCapabilityMistaken = entry1("WPHX7241", "`Capability.custom` names a role or a user level, not a capability",
		"Write `{capability}`");

	public static final CustomCapabilityNear = entry2("WPHX7242",
		"`Capability.custom` names a capability that is one letter or swap away from one of WordPress's own",
		"If you mean WordPress's, write `{capability}`; if it is a capability of your own, give it a more distinct name, such as `{example}`");

	public static final RouteNamedTwice = entry1("WPHX7243",
		"Two routes with the same method differ only in the patterns of their path values, so the REST client would have one name for both",
		"Rename a value of `{path}` and its handler parameter in one of the two routes");

	public static final RestCallOnServer = entry1("WPHX7244", "`Rest.use` or `Rest.call` is in server code, but only the editor package sends requests",
		"Call `{handler}` itself, or move this code into the editor package");

	public static final RestCallNoRoute = entry1("WPHX7245", "`Rest.use` or `Rest.call` names a method that serves no route of the plugin",
		"Add a route for `{handler}` to `routes` of `WordPress.plugin`, or name the handler of a route");

	public static final RestCallManyRoutes = entry1("WPHX7246", "`Rest.use` or `Rest.call` names a handler that serves more than one route",
		"Give the route that this code calls a handler of its own, which may call `{handler}`");

	public static final RestCallUnknownValue = entry2("WPHX7247", "`Rest.use` or `Rest.call` gives a value that the route does not take",
		"Rename `{value}` to {choice}, or remove it");

	public static final RestCallNoValues = entry1("WPHX7248", "`Rest.use` or `Rest.call` gives a value to a route that takes none",
		"Remove `{value}`, or give the handler a parameter for it");

	public static final RestCallValuesNotRecord = entry1("WPHX7249", "`Rest.use` or `Rest.call` is given something else than a record for the route's values",
		"Write the values as a record, such as `{record}`");

	public static final RestCallUnused = entry0("WPHX7250", "The answer of a `Rest.call` is not used, so a failure would pass unseen",
		"Add `.then(answered, failed)`, with one function for the answer and one for the error");

	public static final RestCallNotHandler = entry0("WPHX7251",
		"`Rest.use` or `Rest.call` is given a variable or another expression in place of a route's handler",
		"Pass the method that the route names, such as `Recipes.find`, by its name");

	public static final RouteInBrowserCode = entry0("WPHX7252", "`Rest.get` or another route declaration is in browser code",
		"Call a route by its handler: `Rest.use(Recipes.find, {id: 7})` in a component to read, or `Rest.call` in an event handler");

	// WPHX7261-7269: the ability of a route.
	public static final AbilityTextMissing = entry2("WPHX7261",
		"A route's ability has no `name`, `label` or `description`, by which people and agents find and choose it", "Add `{option}`: {what}");

	public static final AbilityTextInvalid = entry1("WPHX7262",
		"The `label` or `description` of a route's ability is empty, has a space at one end, a control character, or a `printf` placeholder such as `%s` or the `% d` of `100% done`",
		"Write `{option}` as one line of text without a space at either end, and a percent sign as a word, such as `100 percent done`");

	public static final AbilityNameInvalid = entry1("WPHX7263", "The `name` of a route's ability is not lowercase words joined by hyphens",
		"Rename it to `{name}`; the plugin's slug is added in front");

	public static final AbilityNameTwice = entry0("WPHX7264", "The abilities of two routes have one name, and WordPress registers only the first",
		"Give one of the two abilities another `name`");

	public static final PublicAbilityShown = entry1("WPHX7265",
		"The ability of a `Public` route sets `showInRest` or `showInMcp`, which would let agents call it without a permission check",
		"Remove `{option}`, or give the route a permission such as `UserCan(Read)`, which also closes the route to visitors");

	public static final ReadAbilityDestructive = entry0("WPHX7266",
		"The ability of a `GET` route sets `destructive`, but WordPress treats it as one that only reads",
		"Remove `destructive`, or declare the route with a write call such as `Rest.delete`");

	public static final AbilityFlagNotLiteral = entry1("WPHX7267",
		"`showInRest`, `showInMcp`, `destructive` or `idempotent` of a route's ability is not the literal `true` or `false`",
		"Write `{option}: true` or `{option}: false`");

	// WPHX73nn: settings pages.
	public static final SettingsClassListedTwice = entry1("WPHX7301", "A settings class is listed twice in `settings`", "Remove this `{entry}` entry");

	public static final SettingsPageSlugEmpty = entry2("WPHX7302",
		"A settings class after the first is named only `Settings`, so its page slug adds nothing to the plugin slug",
		"Rename `{class}` after what its page holds, such as `AdvancedSettings` for the page slug `{slug}`");

	public static final SettingsPageSlugCharacter = entry2("WPHX7303",
		"A settings class's name gives a page slug with a character other than a lowercase letter, a digit or a hyphen", "Rename `{class}` to `{name}`");

	public static final PluginSlugTaken = entry1("WPHX7304",
		"The plugin slug, which is the slug of the first settings page and the start of every option, is a name that WordPress uses for its own settings",
		"Set `projectId` in `wordpress-hx.json` to `{slug}`");

	public static final SettingsPageSlugTwice = entry2("WPHX7305", "Two settings classes give one page slug", "Rename `{class}`, such as to `{name}`");

	public static final TitleFromPluginName = entry2("WPHX7306",
		"A settings page has no `title`, and the plugin name, its title by default, is not text that a title can hold",
		"Give the page a title, such as `SettingsPage.of({class}, {title: \"{text}\"})`");

	public static final SettingsTitleTwice = entry2("WPHX7307", "Two settings pages have one title",
		"Give `{class}` another title, such as `title: \"{text}\"`");

	public static final DisplayTextNotPlain = entry1("WPHX7308",
		"A settings page title, a field label, or a post type's or taxonomy's `singular` or `plural` is empty, has a space at one end, has more than 100 characters, or has a character other than an ASCII letter, a digit, a space or one of `. , : ; ! ? ( ) ' _ / -`",
		"Write it as `\"{text}\"`");

	public static final LoadWithoutIntro = entry0("WPHX7309", "A settings page sets `load` but no `intro`, the only function that takes what `load` returns",
		"Remove `load`");

	public static final SettingsModuleShared = entry2("WPHX7310", "A settings class shares its module with another type",
		"Move `{type}` into its own file, `{file}`");

	public static final SettingsConstructor = entry1("WPHX7311", "A settings class declares its own constructor", "Remove the constructor of `{class}`");

	public static final UnknownSettingMetadata = entry2("WPHX7312", "A settings field has metadata other than `@:label` and `@:option`",
		"Rename `{metadata}` to {choice}, or remove it");

	public static final SettingMetadataTwice = entry1("WPHX7313", "A settings, post meta or block context field has `@:label`, `@:option` or `@:key` twice",
		"Remove one of the two `{metadata}`");

	public static final SettingFieldName = entry2("WPHX7314",
		"A settings or post meta field name has a digit, two capitals in a row or a character other than a letter, or does not start with a lowercase letter",
		"Rename `{field}` to `{name}`");

	public static final SettingDefaultNotAscii = entry2("WPHX7315",
		"The `String` default of a setting or a post meta field has a character outside printable ASCII",
		"Replace `{character}` in the default of `{field}` with printable ASCII characters");

	public static final SettingOptionName = entry2("WPHX7316",
		"A setting's option name is not the plugin's option prefix followed by lowercase letters, digits and `_`, at most 191 characters in all",
		"Name the option of `{field}` with `@:option(\"{option}\")`");

	public static final SettingCoreOption = entry2("WPHX7317", "A setting stores an option that WordPress itself uses",
		"Store `{field}` in another option, such as with `@:option(\"{option}\")`");

	public static final SettingsOptionTwice = entry2("WPHX7318", "Two settings fields store one option",
		"Store `{field}` in another option, such as with `@:option(\"{option}\")`");

	public static final SanitizeNotObject = entry1("WPHX7319", "A `sanitize` option is not an object literal that maps fields to methods",
		"Write `sanitize` as an object literal, such as `{example}`");

	public static final SanitizeUnknownField = entry2("WPHX7320", "A `sanitize` option names a field that its class does not have",
		"Rename `{field}` to {choice}, or remove it");

	public static final SanitizeWithoutValue = entry2("WPHX7321", "A sanitize callback takes no parameter for the submitted value",
		"Add `{parameter}` as the parameter of `{callback}`");

	public static final SanitizeResultType = entry2("WPHX7322", "A sanitize callback returns another type than the setting or post meta value it sanitizes",
		"Change the return type of `{callback}` to `{type}`");

	public static final IntroParameters = entry2("WPHX7323",
		"A settings page intro does not take exactly the page's settings class and then, when the page has `load`, what `load` returns",
		"Change the parameters of `{callback}` to `{parameters}`");

	public static final SettingsBeforeValue = entry2("WPHX7324", "A callback takes a value that WordPress passes after a settings parameter",
		"Move `{parameter}` before `{settings}`");

	public static final SettingsClassNotListed = entry2("WPHX7325",
		"A callback takes an object whose class is not a settings class that `WordPress.plugin` lists", "Change the type of `{parameter}` to {choice}");

	public static final SettingsClassTwice = entry2("WPHX7326", "A callback takes one settings class twice", "Remove `{parameter}` from `{callback}`");

	public static final SettingsUrlNotListed = entry1("WPHX7327",
		"`SettingsPage.url` names a class that `settings` of `WordPress.plugin` does not list, so no settings page has that URL",
		"Add `SettingsPage.of({class})` to `settings`");

	// WPHX7350-7379: admin notices.
	public static final NoticeListedTwice = entry1("WPHX7351", "One message function is listed twice in `notices`",
		"Remove the second `AdminNotice.of({function})`, and add its screens to the first one's `screens`");

	public static final NoticeTextResult = entry2("WPHX7352",
		"An admin notice's message function outside the markup package returns another type than exactly `String`",
		"Change the return type of `{function}` to `String`, or move it into `{markup}` and return `ServerMarkup`");

	public static final UnknownNoticeType = entry2("WPHX7353", "An admin notice's `type` names a type that `NoticeType` does not have",
		"Rename `{name}` to {choice}");

	public static final NoticeTypeNotInPlace = entry1("WPHX7354", "An admin notice's `type` is not a `NoticeType` constant written in the call",
		"Write the type as a constant in the call, such as `type: {constant}`");

	public static final NoticeFlagNotLiteral = entry0("WPHX7355", "An admin notice's `dismissible` is not the literal `true` or `false`",
		"Write `dismissible: true` or `dismissible: false`");

	public static final NoticeCapabilityNotInPlace = entry0("WPHX7356",
		"An admin notice's `capability` is not a `Capability` constant or a `Capability.custom` call written in the call",
		"Write the capability in the call, such as `capability: ManageOptions`");

	public static final NoticeCapabilityRefused = entry0("WPHX7357",
		"An admin notice's `capability` is one that every user has, that no user has, or one that is about one post or user",
		"Give the notice a capability that some users have and that is not about one post or user, such as `capability: ManageOptions`, or remove `capability` to show it to every user");

	public static final ScreensNotListed = entry1("WPHX7358", "An admin notice's `screens` is not an array literal",
		"Write `screens` as an array literal, such as `{example}`");

	public static final UnknownScreen = entry2("WPHX7359",
		"An admin notice's screen is a string, a type conversion or another expression instead of `Dashboard`, `Plugins` or a settings class written directly",
		"Replace `{screen}` with {choice}");

	public static final ScreenTwice = entry1("WPHX7360", "An admin notice's `screens` names one screen twice", "Remove the second `{screen}`");

	public static final ScreensEmpty = entry0("WPHX7361", "An admin notice's `screens` is empty, so the notice would show on no screen",
		"Name a screen, such as `screens: [Dashboard]`, or remove `screens` to show the notice on every admin screen");

	public static final NoticeNameless = entry2("WPHX7362", "An admin notice's message function has no letter or digit in its name",
		"Rename `{function}`, such as to `{name}`");

	public static final NoticeIdTwice = entry2("WPHX7363",
		"Two message functions give their notices the same HTML id, as `greetingNotice` and `greeting_notice` do", "Rename `{function}`, such as to `{name}`");

	public static final ScreenClassNotListed = entry1("WPHX7364",
		"An admin notice's screen names a class that `settings` of `WordPress.plugin` does not list", "Add `SettingsPage.of({class})` to `settings`");

	public static final ScreenNameAmbiguous = entry2("WPHX7365",
		"A settings class named `Dashboard` or `Plugins` is written in `screens` by a name that also names WordPress's own screen",
		"Replace `{screen}` with {choice}");

	// WPHX7380-7399: admin pages and the actions that their forms run.
	public static final AdminPageWithoutCapability = entry0("WPHX7380", "An admin page names no `capability`",
		"Name the capability that a user needs, such as `capability: EditOthersPosts`");

	public static final AdminCapabilityNotInPlace = entry0("WPHX7381",
		"The `capability` of an admin page or an action is not a `Capability` constant or a `Capability.custom` call written in the call",
		"Write the capability in the call, such as `capability: ManageOptions`");

	public static final AdminCapabilityRefused = entry0("WPHX7382",
		"The `capability` of an admin page or an action is one that every user has, that no user has, or one that is about one post, user or other object",
		"Name a capability that some users have and that is not about one object, such as `capability: EditOthersPosts`");

	public static final AdminPageSlugTwice = entry2("WPHX7383",
		"The class of an admin page's body function gives the page the slug of another admin page or of a settings page",
		"Move `{function}` into a class of another name, such as `{name}`");

	public static final AdminPageBodyTakesNothing = entry1("WPHX7384", "An admin page's body takes no parameter and the page has no `load`",
		"Add `load` to the page, and take what it returns as the parameter of `{function}`");

	public static final AdminPageBodyWithoutData = entry2("WPHX7385", "An admin page's body does not take what `load` returns as its first parameter",
		"Add `{parameter}` as the first parameter of `{function}`");

	public static final ActionWithoutForm = entry1("WPHX7386", "An admin page's action does not take a form class first",
		"Give `{function}` a form class as its first parameter, such as `form:Reschedule`, a `@:structInit final class` with a field for each value the form sends");

	public static final ActionResultType = entry1("WPHX7387", "An admin page's action returns something other than an `ActionResult`",
		"Change the return type of `{function}` to `wordpresshx.ActionResult`");

	public static final FormClassTwice = entry1("WPHX7388", "Two actions take one form class", "Give `{function}` a form class of its own");

	public static final FormFieldShape = entry1("WPHX7389",
		"A field of a form class is not `public final`, has a default, or has a type other than `String`, `Int`, `Bool` or `PostOf` a post type class",
		"Declare the field as `{field}`");

	public static final FormFieldName = entry2("WPHX7390",
		"A field of a form class is named `action`, or is not a lowercase letter and then letters and digits", "Rename `{field}`, such as to `{name}`");

	public static final UnknownFormAction = entry1("WPHX7391", "`AdminPage.action` names a class that no action of an admin page takes",
		"Add the function that takes `{class}` to the `actions` of an `AdminPage.of`");

	public static final FormClassNameTwice = entry2("WPHX7392", "Two form classes give their actions one name, which comes from the class name",
		"Rename the class `{class}`, such as to `{name}`");

	public static final FormPostNotDeclared = entry1("WPHX7393",
		"A field of a form class is a `PostOf` a class that `postTypes` of `WordPress.plugin` does not declare", "Add `PostTypes.of({class})` to `postTypes`");

	public static final ActionEntryIncomplete = entry1("WPHX7394", "An entry of `actions` in braces has no `run` or no `capability`",
		"Write the entry as `{entry}`");

	// WPHX74nn: blocks, and the root element of a dynamic block's markup.
	public static final BlockRootNotOneElement = entry0("WPHX7401", "A dynamic block's render function returns something other than one element",
		"Wrap what this `return` gives in one element, such as `<section>...</section>`, or return `Markup.empty()` to render nothing");

	public static final DeprecatedOutsideStaticBlock = entry0("WPHX7402",
		"`Blocks.deprecated` is called outside the `deprecations` of a `Blocks.staticBlock`",
		"Move this `Blocks.deprecated` call into the `deprecations` array of the `Blocks.staticBlock` whose earlier saved form it describes");

	public static final OptionOfOtherBlockKind = entry1("WPHX7403",
		"A static block sets `render`, `load` or `context`, or a dynamic block sets `save` or `deprecations`, which only the other kind of block takes",
		"Remove `{option}`");

	public static final BlockNameTaken = entry1("WPHX7404",
		"Two blocks have one name, one part after the `/`, which names their directory, or names that give the generated PHP one render method",
		"Give this block another name, such as `name: \"{name}\"`");

	public static final InvalidBlockName = entry1("WPHX7405",
		"A block name is not a namespace and a name joined by one `/`, each a lowercase letter followed by lowercase letters, digits or hyphens",
		"Name the block with `name: \"{name}\"`");

	public static final CoreBlockNamespace = entry1("WPHX7406", "A block name is in the namespace `core`, which belongs to WordPress's own blocks",
		"Name the block with `name: \"{name}\"`");

	public static final AttributeNameTaken = entry2("WPHX7407",
		"An attribute of a dynamic block has the name of a variable that the generated PHP of its render function uses itself",
		"Rename `{field}`, such as to `{name}`");

	public static final RenderParameters = entry2("WPHX7408",
		"A dynamic block's render function does not take the block's attributes class first and then, when the block has them, its context class, its inner content and what `load` returns, in that order",
		"Change the parameters of `{callback}` to start with `{parameters}`");

	public static final BlockReadsLocal = entry1("WPHX7409",
		"A block declaration reads a local variable of the code around `WordPress.plugin`, which the browser script that registers the block does not have",
		"Replace `{local}` with a static field or a literal");

	public static final BlockStylesheet = entry1("WPHX7410",
		"A block's `style` is not the path of a `.css` file in one of the project's asset roots, written from the project root",
		"Set `style` to the path of the block's stylesheet from the project root, such as `\"{example}\"`");

	public static final ContextUndeclared = entry2("WPHX7411",
		"A dynamic block's render function takes, after the attributes, a class that holds WordPress's own context values, such as `postId`, but the block names no `context`",
		"Add `context: {class}` to the options of `{declaration}`");

	public static final CoreContextName = entry2("WPHX7412",
		"A field of a block's context class is named like one of WordPress's own context values, `postId`, `postType` or `queryId`, but not exactly",
		"Rename `{field}` to `{name}`");

	public static final UsesContextWritten = entry1("WPHX7413", "A block sets `usesContext`, which wphx writes from the block's context class",
		"Replace it with `context: <a class whose fields are the context names>`, such as `context: {example}`");

	public static final ContextKey = entry0("WPHX7414", "A block context key is missing, repeated or not namespaced",
		"Give each provided field its own namespaced key, such as `@:key(\"acme/tone\")`");

	public static final CoreContextKey = entry0("WPHX7415", "A field named for a WordPress context value sets its own key",
		"Remove `@:key` to read the WordPress value or rename the field to read a different value");

	public static final ContextAttribute = entry2("WPHX7416", "A block provides a context field without a matching stored attribute",
		"Provide `{field}` from a saved `{type}` attribute of the same name");

	public static final EditContextParameter = entry1("WPHX7417", "An edit view takes a second parameter other than its block's required context class",
		"Take `context:{class}` after the edit props or remove the second parameter");

	public static final EditContextConstructor = entry1("WPHX7418",
		"An edit view's context class declares a constructor that can change the values WordPress gives it",
		"Remove the constructor of `{class}` so that the editor uses the declared fields directly");

	// WPHX75nn: loaders.
	public static final TrustedTypeInLoaderResult = entry2("WPHX7501",
		"A loader's result holds an abstract other than an enum abstract, such as `ServerMarkup` or `KsesHtml`, which markup would trust without checking it again",
		"Change `{type}` to `{underlying}`");

	public static final LoaderResultShape = entry2("WPHX7502",
		"A loader returns `Void`, one value, or an `Array` of something other than records or `String` values, where markup takes a record, an `Array` of records or an `Array<String>`",
		"Change the return type of `{loader}` to a record, an `Array` of records or `Array<String>`, such as `{example}`");

	public static final NestedLoaderField = entry1("WPHX7503", "A record in a loader's result has a field that holds a record or an `Array`",
		"Replace `{field}` with fields of type `String`, `Int`, `Bool` or an enum abstract over `String` or `Int`");

	// WPHX76nn: editor entries and browser code.
	public static final OtherSideCode = entry2("WPHX7601",
		"Server code uses a module of the editor package, which runs in the browser, or browser code uses a module of the markup package",
		"Move `{module}` out of `{package}`, next to the entry point class");

	public static final EditorMemberOutsidePackage = entry2("WPHX7602",
		"A block view, a view script function or an `Editor` entry names a member of a class outside the editor package, which holds the plugin's browser code",
		"Move `{member}` into `{editor}`");

	public static final InvalidSidebarName = entry1("WPHX7603",
		"A sidebar name is not two or more words of lowercase letters and digits joined by hyphens, starting with a letter",
		"Name the sidebar with `name: \"{name}\"`");

	public static final SidebarNameTwice = entry1("WPHX7604", "Two sidebars have one name", "Give this sidebar another name, such as `name: \"{name}\"`");

	public static final EditorEntryTwice = entry1("WPHX7605", "Two `Editor.store` or two `Editor.onLoad` entries name one member",
		"Remove this `{entry}` entry");

	public static final InvalidSidebarTitle = entry1("WPHX7606",
		"A sidebar or meta panel title is empty, has more than 100 characters, has a line break or another control character, or has a space at one end",
		"Write it as `\"{text}\"`");

	public static final PostTypesNotArrayLiteral = entry1("WPHX7607", "A sidebar's `postTypes` is not an array literal",
		"Write `postTypes` as an array literal of post type names, such as `{example}`");

	public static final PostTypesEmpty = entry0("WPHX7608",
		"A sidebar's `postTypes` lists no post type, where leaving it out shows the sidebar in every block editor", "Remove `postTypes`");

	public static final InvalidPostType = entry1("WPHX7609",
		"A post type name is not a lowercase letter followed by up to 19 lowercase letters, digits or underscores", "Rename the post type to `{name}`");

	public static final PostTypeTwice = entry1("WPHX7610", "A sidebar's `postTypes` lists one post type twice", "Remove one of the two `{postType}` entries");

	public static final SidebarOwnPostTypeByName = entry1("WPHX7611",
		"A sidebar's `postTypes` names one of the plugin's own post types by its name in quotes, which a renamed class or a changed `name` does not follow",
		"Write the post type class `{class}` in place of the name");

	public static final MetaPanelWithoutMeta = entry1("WPHX7612", "A meta panel names a post type whose class has no fields, so it has no meta to edit",
		"Add a field to `{class}`, or remove this `Editor.metaPanel` entry");

	public static final MetaPanelWithoutEditor = entry1("WPHX7613",
		"A meta panel names a post type without `Editor` in its `supports`, whose posts WordPress opens in the classic editor, which shows no panels",
		"Add `Editor` to the `supports` of `PostTypes.of({class})`");

	public static final MetaPanelCorePostType = entry1("WPHX7614", "A meta panel names `Post` or `Page`, whose meta the plugin does not declare",
		"Name {choice}");

	public static final MetaPanelTwice = entry1("WPHX7615", "Two meta panels name one post type", "Remove this `{entry}` entry");

	public static final EditorPluginNameTaken = entry1("WPHX7616", "A sidebar has the editor plugin name of a meta panel of the plugin",
		"Give the sidebar another name, such as `name: \"{name}\"`");

	public static final MetaPanelOtherOption = entry2("WPHX7617",
		"A meta panel sets `postTypes`, which only a sidebar takes, or another option beside its `title` and `controls`", "Remove `{option}`: {reason}");

	public static final MetaControlType = entry2("WPHX7618",
		"A meta panel's control is not a component that takes the `MetaControl` of its field's type and returns a node",
		"Change `{control}` to take `control:MetaControl<{type}>` and return `BrowserNode`");

	public static final MetaPanelAllHidden = entry1("WPHX7619", "A meta panel's `controls` hides every field, so the panel would show nothing",
		"Remove this `{entry}` entry");

	public static final ControlsNotObject = entry1("WPHX7620", "A meta panel's `controls` is not an object literal that maps fields to `Hidden` or a control",
		"Write `controls` as an object literal, such as `{example}`");

	public static final TypeScriptFile = entry1("WPHX7621",
		"An `@:jsRequire` names a file by a relative path, or a file that is missing, is not TypeScript or is not in a source root",
		"Write the path of the `.ts` or `.tsx` file from the project root, such as `@:jsRequire(\"{path}\", ...)`");

	public static final NpmPackage = entry0("WPHX7622",
		"An `@:jsRequire` names a webpack loader, a web address or other text that is neither a file of the project nor an npm package",
		"Name a `.ts` or `.tsx` file of the project by its path from the project root, or an npm package by its name");

	public static final EditorOfHiddenPostType = entry1("WPHX7623",
		"A sidebar or a meta panel names a post type with `hiddenFromVisitors`, whose posts WordPress opens in the classic editor, which shows neither",
		"Remove {entry}. Only if every visitor may read these posts, remove `hiddenFromVisitors` instead");

	// WPHX77nn: the markup package.
	public static final MarkupUsedOutside = entry2("WPHX7701",
		"Code outside the markup package uses a module of it, other than in a registration of `WordPress.plugin`",
		"Use `{module}` only in a `WordPress.plugin` registration, or move what this code needs out of `{markup}`");

	public static final ApiInMarkup = entry1("WPHX7702",
		"Code in the markup package uses `wordpresshx.api`, directly or through other project code, but markup only renders the values it is given",
		"Call `{api}` in a loader instead, and take what it returns as a parameter of the render function or intro");

	public static final AdminUrlOutsideMarkup = entry2("WPHX7703",
		"`SettingsPage.url`, `PostTypes.listUrl` or `PostTypes.newUrl` is called outside the markup package, the only code that writes the link it gives into HTML",
		"Move this `{call}` call into a function of `{markup}`");

	public static final ApiWriteInMarkup = entry0("WPHX7704",
		"Code in the markup package writes with `Posts`, directly or through other project code, but markup only renders the values it is given",
		"Move the write out of the code that markup calls, to the action of a form, a write route or a hook callback");

	public static final DateInMarkupText = entry0("WPHX7705",
		"A text in the markup package has a `PostDate` in it, which would show the visitor the date in UTC",
		"Let the loader give the markup a text of the date, such as a field `day: post.date.formatDate()` in the record that it returns");

	public static final HookFiredInMarkup = entry0("WPHX7706",
		"Code in the markup package fires a hook, directly or through other project code, but markup only renders the values it is given",
		"Fire the hook in a loader or a hook callback, and give the markup what a filter returns as a value of the loader's record");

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

	public static final TranslatedMarkupValue = entry2("WPHX7865", "A value in a translated text is HTML or a URL",
		"Print `{value}` in the markup outside the translated text, such as `{example}`");

	// WPHX79nn: the program that wphx test runs.
	public static final TestTypeNotClass = entry1("WPHX7901", "A test module's main type is not a class",
		"Declare `{module}` as a class with public static test functions");

	public static final TestExternValue = entry1("WPHX7902", "A test compile reads a value of an `extern enum abstract`, which the target does not have",
		"Put the code that reads it between `#if !{target}` and `#end`");

	// WPHX7920-7999: post types and their post meta.
	public static final FindKeyForm = entry1("WPHX7920",
		"`Posts.find` is not given exactly one thing to find a post by: its id, its slug or a post meta value", "Write an id, or one key such as `{example}`");

	public static final CoreTaxonomyNotOnType = entry1("WPHX7921",
		"`Category` or `Tag`, a taxonomy of WordPress's posts, is named with another post type, which does not have it",
		"Declare a taxonomy for `{postType}` with `Taxonomies.of`, and name its class");

	public static final DateNotPostDate = entry1("WPHX7922",
		"The `date` of a write is a text or a Haxe `Date`, and not a `PostDate`, which says whose clock it is on", "Write {choice}");

	public static final ParentNotHierarchical = entry0("WPHX7923",
		"A write sets the `parent` of a post, or a list asks for one, but the post type is not hierarchical",
		"Remove `parent`; only a `Page` has one, and a post type with `hierarchical: true` in its `PostTypes.of`");

	public static final ImageNotSupported = entry1("WPHX7924", "A write sets the featured image of a post, or a read asks for it, but the post type has none",
		"Remove the featured image, or add `Thumbnail` to the `supports` of `PostTypes.of({class})`");

	public static final RemovedRead = entry1("WPHX7925", "`Posts.get` or `Posts.query` is called, which `Posts.find` and `Posts.list` replace", "Write {read}");

	public static final PartsNotListed = entry0("WPHX7926",
		"The `with` of a read is not an array literal, so the compiler does not know which fields the posts have",
		"Write the list in the call, such as `with: [Author, FeaturedImage(Medium)]`");

	public static final UnknownPart = entry2("WPHX7927", "The `with` of a read lists something that is no `PostPart`, or a `FeaturedImage` without its size",
		"Replace `{part}` with {choice}");

	public static final PartTwice = entry1("WPHX7928", "The `with` of a read lists a part twice", "Remove one `{part}`");

	public static final PageOfAll = entry2("WPHX7929", "`Posts.listAll` sets `perPage` or `page`, but it gives every post, not a page of them",
		"Remove `{option}`, or call `{list}` for one page");

	public static final OrderOfIds = entry0("WPHX7930", "A list of `ids` sets `order` without `orderBy`, but such a list keeps the order of the IDs",
		"Remove `order`, or add what to sort by, such as `orderBy: Title`");

	public static final HiddenPostTypeShown = entry1("WPHX7931",
		"A post type with `hiddenFromVisitors` sets an option that only a post type with pages has: `urlSlug`, `hasArchive`, or `Comments` or `Trackbacks` in `supports`; or a taxonomy only of such post types sets `urlSlug`",
		"Remove `{option}`. Only if every visitor may read these posts, remove `hiddenFromVisitors` instead");

	public static final HiddenPostLink = entry1("WPHX7932", "Code reads the `link` of a post whose type has `hiddenFromVisitors`, so that it has no page",
		"Remove `{link}`. Only if every visitor may read these posts, remove `hiddenFromVisitors` instead");

	public static final HiddenPostTypeRestSave = entry1("WPHX7933",
		"`PostTypes.restSaved` names a post type with `hiddenFromVisitors`, which WordPress's REST API never saves",
		"Write `PostTypes.afterSave({class})`, which runs after every save. If the callback takes `creating`, rename it to `update` and reverse its test: `update` is false for a new post");

	public static final InvalidUrlSlug = entry1("WPHX7934",
		"The `urlSlug` of a post type or taxonomy is not lowercase words and digits joined by hyphens, with at least one letter",
		"Set `urlSlug` to `\"{slug}\"`");

	public static final PostFieldNotWritten = entry1("WPHX7950",
		"`Posts.create` or `Posts.update` names a field of a post that `Posts` cannot write yet, such as its password",
		"Remove `{field}`, or write it with a WordPress function that you declare as a Haxe extern");

	public static final PostTypeClassName = entry2("WPHX7951",
		"A post type or taxonomy class's name has a character other than a letter, or two capitals in a row", "Rename `{class}`, such as to `{name}`");

	public static final PostTypeNameTooLong = entry1("WPHX7952",
		"The post type name that a post type class gives has more than 20 characters, which WordPress refuses",
		"Add `name: \"{name}\"` to the post type, a name of at most 20 characters that starts with a prefix of your own");

	public static final InvalidPostTypeName = entry1("WPHX7953",
		"A post type's `name` is not a lowercase letter followed by at most 19 lowercase letters, digits and underscores", "Set `name` to `\"{name}\"`");

	public static final ReservedPostTypeName = entry1("WPHX7954",
		"A post type or taxonomy name conflicts with a WordPress post type, taxonomy, query variable, REST route or REST save hook",
		"Set `name` to `\"{name}\"`");

	public static final PostTypeListedTwice = entry1("WPHX7955", "A post type class is listed twice in `postTypes`",
		"Remove the second `PostTypes.of({class})`");

	public static final PostTypeNameTwice = entry2("WPHX7956", "Two post types have one name", "Give `{class}` another name, such as `name: \"{name}\"`");

	public static final PostTypeSlugTaken = entry2("WPHX7957",
		"The URL slug of a post type or taxonomy, its `urlSlug` or else its class name in kebab case, is one that WordPress itself or another post type or taxonomy of the plugin uses",
		"Give `{class}` another URL slug, such as `urlSlug: \"{slug}\"`");

	public static final SupportsNotListed = entry1("WPHX7958", "A post type's `supports` is not an array literal of `PostTypeSupport` constants",
		"Write `supports` as an array literal, such as `{example}`");

	public static final SupportTwice = entry1("WPHX7959", "A post type's `supports` lists a feature twice", "Remove the second `{feature}`");

	public static final PostTypeFlagNotLiteral = entry1("WPHX7960",
		"A post type's or taxonomy's `hierarchical`, `hasArchive` or `hiddenFromVisitors` is not the literal `true` or `false`",
		"Write `{option}: true` or `{option}: false`");

	public static final InvalidMenuIcon = entry1("WPHX7961",
		"A post type's `menuIcon` is not the name of a Dashicons icon without `dashicons-`: lowercase words and digits joined by hyphens",
		"Set `menuIcon` to `\"{icon}\"`");

	public static final UnknownMetaMetadata = entry2("WPHX7962", "A post meta field has metadata other than `@:label` and `@:key`",
		"Rename `{metadata}` to {choice}, or remove it");

	public static final InvalidMetaKey = entry2("WPHX7963",
		"A post meta key is not an optional `_` and a lowercase letter followed by lowercase letters, digits and `_`, at most 255 characters in all",
		"Name the key of `{field}` with `@:key(\"{key}\")`");

	public static final CoreMetaKey = entry2("WPHX7964", "A post meta field stores a meta key that WordPress itself uses",
		"Store `{field}` under another key, such as with `@:key(\"{key}\")`");

	public static final MetaKeyTwice = entry2("WPHX7965", "Two fields of a post type class store one meta key",
		"Store `{field}` under another key, such as with `@:key(\"{key}\")`");

	public static final AuthNotObject = entry1("WPHX7966", "A post type's `auth` is not an object literal that maps post meta fields to capabilities",
		"Write `auth` as an object literal, such as `{example}`");

	public static final UnknownMetaField = entry2("WPHX7967",
		"A post type's `auth`, or a meta panel's `controls`, names a field that the post type class does not have",
		"Rename `{field}` to {choice}, or remove it");

	public static final AuthCapabilityNotInPlace = entry1("WPHX7968",
		"A capability in `auth` is not a `Capability` constant or a `Capability.custom` call written in place",
		"Write the capability in `auth`, such as `{example}`");

	public static final AuthCapabilityRefused = entry1("WPHX7969",
		"A capability in `auth` is one that every user has, that no user has, or that WordPress checks for one post, user or other item",
		"Give `{field}` a capability that some users have and that WordPress checks without naming an item, such as `ManageOptions`, or remove it from `auth`");

	public static final MetaOptionWithoutFields = entry1("WPHX7970", "A post type sets `sanitize` or `auth`, but its class has no fields", "Remove `{option}`");

	public static final MetaFieldCaseTwice = entry2("WPHX7971",
		"Two fields of a post type class have names that differ only in letter case, which the generated PHP cannot tell apart",
		"Rename `{field}` or `{other}` so that the names differ by more than letter case");

	public static final UnknownSupport = entry2("WPHX7972", "A post type's `supports` names a feature that `PostTypeSupport` does not have",
		"Rename `{name}` to {choice}");

	public static final TaxonomyNameTooLong = entry1("WPHX7973",
		"The taxonomy name that a taxonomy class gives has more than 32 characters, which WordPress refuses",
		"Add `name: \"{name}\"` to the taxonomy, a name of at most 32 characters that starts with a prefix of your own");

	public static final InvalidTaxonomyName = entry1("WPHX7974",
		"A taxonomy's `name` is not a lowercase letter followed by at most 31 lowercase letters, digits and underscores", "Set `name` to `\"{name}\"`");

	public static final TaxonomyListedTwice = entry1("WPHX7975", "A taxonomy class is listed twice in `taxonomies`",
		"Remove the second `Taxonomies.of({class})`");

	public static final TaxonomyNameTwice = entry2("WPHX7976", "A taxonomy has the name of another taxonomy or of a post type of the plugin",
		"Give `{class}` another name, such as `name: \"{name}\"`");

	public static final TaxonomyFields = entry1("WPHX7977", "A taxonomy class has fields, which would be term meta, and term meta is not supported yet",
		"Remove the fields of `{class}`");

	public static final TaxonomyWithoutPostTypes = entry1("WPHX7978", "A taxonomy names no post type to attach to",
		"Add the post types, such as `postTypes: [{example}]`");

	public static final TaxonomyPostTypesNotList = entry1("WPHX7979", "A taxonomy's `postTypes` is not an array literal",
		"Write `postTypes` as an array literal, such as `postTypes: [{example}]`");

	public static final UnknownPostTypeReference = entry2("WPHX7980",
		"A post type reference names a class that `postTypes` of `WordPress.plugin` does not declare",
		"Add `PostTypes.of({class})` to `postTypes`, or name {choice}");

	public static final PostTypeReferenceForm = entry1("WPHX7981",
		"A post type reference is not a post type class of the plugin, `Post` or `Page`, written directly, not through a constant, a string or a type conversion",
		"Replace it with {choice}");

	public static final TaxonomyPostTypeTwice = entry1("WPHX7982", "A taxonomy's `postTypes` names one post type twice", "Remove the second `{postType}`");

	public static final SidebarPostTypeAlias = entry2("WPHX7983",
		"A sidebar's post type reference, or the `PostTypes.of` call of its post type, names the class by another name than its own, which the separately compiled editor script cannot match",
		"Replace {name} with `{class}`");

	public static final MetaFilterUnknownField = entry2("WPHX7984", "A post query's `meta` names a field that the post type class does not have",
		"Rename `{field}` to {choice}, or remove it");

	public static final MetaFilterFieldCount = entry1("WPHX7985", "A post query's `meta` does not name exactly one post meta field",
		"Keep one field in `meta`, such as `{example}`");

	public static final MetaFilterWithoutMeta = entry0("WPHX7986",
		"A post query sets `meta`, but its post type has no post meta: `Post`, `Page`, or a post type class without fields", "Remove `meta`");

	public static final QueryFilterForm = entry2("WPHX7987", "A post query's `term` or `meta` is not an object literal of the fields it takes",
		"Write `{option}` as an object literal, such as `{example}`");

	public static final UnknownTaxonomyReference = entry2("WPHX7988",
		"A taxonomy reference names a class that `taxonomies` of `WordPress.plugin` does not declare",
		"Add `Taxonomies.of({class}, {postTypes: [{postType}]})` to `taxonomies`");

	public static final TaxonomyNotAttached = entry2("WPHX7989", "A taxonomy reference names a taxonomy that is not attached to the post type that is read",
		"Add `{postType}` to the `postTypes` of `Taxonomies.of({class})`");

	public static final TaxonomyReferenceForm = entry1("WPHX7990", "A taxonomy reference is a string, a constant or a conversion, not a taxonomy class name",
		"Replace it with {choice}");

	public static final TermsPostNotRead = entry0("WPHX7991", "The post of `Terms.forPost` is not a post record that `Posts.find` or `Posts.list` returns",
		"Pass a post that `Posts.find` or `Posts.list` returned, a `PostOf<T>` or a `Post`");

	public static final TermFilterWithoutSlug = entry1("WPHX7992", "A post query's `term` names a taxonomy but no `slug`",
		"Add `slug` to `term`, such as `{example}`");

	public static final UpdatePostNotTyped = entry0("WPHX7993",
		"The post of a write, such as `Posts.update`, or of a read of its content, is not a post that `Posts` read",
		"Pass a `Post`, or a `PostOf` of one post type class, such as the post that `Posts.find(Task, id)` returned");

	public static final UpdateUnknownField = entry2("WPHX7994", "`Posts.create` or `Posts.update` names a field that the post does not have",
		"Rename `{field}` to {choice}, or remove it");

	public static final UpdateFieldsForm = entry1("WPHX7995",
		"The fields of `Posts.create` or `Posts.update`, or their `terms` or `meta`, are not an object literal with at least one field",
		"Write the values as an object literal, such as `{example}`");

	public static final UpdateWithoutMeta = entry1("WPHX7996", "A write sets `meta` for a post type class without fields",
		"Add a field to `{class}`, such as `public final due = \"\";`, or remove `meta`");

	public static final UpdateResultUnused = entry1("WPHX7997",
		"The result of a write, such as `Posts.update`, is not used, so a refused write would pass unnoticed", "Switch on the result, with the cases {cases}");

	public static final WriteStatusFuture = entry0("WPHX7998",
		"A write sets the status `Future` without a `date`, so WordPress would publish the post at once",
		"Add the date, such as `date: PostDate.site(\"2027-01-05T09:00\")`, or write another status");

	public static final MetaFieldOutsideMeta = entry1("WPHX7999", "A write names a post meta field beside the post's own fields",
		"Write it in `meta`, such as `{example}`");

	// WPHX80nn: WordPress.theme, its templates and their records.
	public static final PluginAndTheme = entry0("WPHX8001", "A project declares both `WordPress.plugin` and `WordPress.theme`",
		"Remove `WordPress.plugin` or `WordPress.theme`, and build the other in its own project");

	public static final SecondTheme = entry0("WPHX8002", "A project declares `WordPress.theme` twice", "Remove this `WordPress.theme` call");

	public static final ThemeWithoutIndex = entry1("WPHX8003", "A theme has no `Index` template, which WordPress needs as `index.php` in every theme",
		"Add `Templates.of(Index, {render})` to `templates`");

	public static final TemplateSlotTwice = entry1("WPHX8004", "Two templates of a theme fill the same place of the template hierarchy",
		"Remove one of the two templates of `{slot}` from `templates`");

	public static final TemplateSlotNotWritten = entry1("WPHX8005", "A template's slot is a variable or an expression, not a `TemplateSlot` constructor",
		"Write the constructor itself, such as `{example}`");

	public static final TemplateParameter = entry1("WPHX8006", "A template, header or footer function does not take the values its place gives",
		"Take {choice}");

	public static final TemplateFieldUnknown = entry2("WPHX8007", "A field of a template record is not a value that the template can read from WordPress",
		"Rename `{field}` to `{name}`, or remove it");

	public static final TemplateFieldType = entry2("WPHX8008", "A field of a template record has another type than the value WordPress gives under its name",
		"Change the type of `{field}` to `{type}`");

	public static final TemplateRecordForm = entry1("WPHX8009", "A template record is not a typedef of required `final` fields",
		"Declare the record as a typedef of `final` fields, such as `{example}`");

	public static final ThemeStylesheet = entry1("WPHX8010", "The `stylesheet` of a theme is not a `.css` file in one of the project's asset roots",
		"Set `stylesheet` to the path of a `.css` file in an asset root, such as `{example}`");

	public static final TemplateOutsideList = entry1("WPHX8011",
		"`Templates.of` or `Templates.external` is called outside the `templates` of `WordPress.theme`",
		"Move this `{call}` call into the `templates` array of `WordPress.theme`");

	public static final TemplateOutsideMarkup = entry2("WPHX8012", "A template, header or footer function is outside the markup package",
		"Move `{function}` into `{markup}`");

	public static final TemplateSlotUnknown = entry2("WPHX8013", "A template's slot is not one of the `TemplateSlot` constructors",
		"Use {use} instead of `{slot}`");

	public static final TemplateFieldElsewhere = entry2("WPHX8014",
		"A field of a template record is a value that WordPress gives at another place of the theme, not at this one",
		"Move `{field}` to {place}, or remove it");

	public static final TemplateSlotMisspelt = entry2("WPHX8015", "A template's slot is a misspelt `TemplateSlot` constructor",
		"Rename `{written}` to `{slot}`");

	public static final TemplateParameterExtra = entry1("WPHX8016", "A template, header or footer function takes a value that its place does not give",
		"Remove `{parameter}`");

	public static final TemplateParametersSwapped = entry2("WPHX8017", "A list template's function takes the record of the request before the posts",
		"Put `{posts}` first: `{signature}`");

	public static final MenuLocationUnread = entry1("WPHX8018", "A theme declares a menu location that no header, footer or `NotFound` function reads",
		"Read it as `final {location}:TemplateTagHtml;` in the record of the header, the footer or `NotFound`, or remove it");

	public static final FieldNeedsSupport = entry1("WPHX8019",
		"A template record reads a value that WordPress gives only with a theme support that `supports` does not list", "Add `{support}` to `supports`");

	public static final MenuLocationName = entry2("WPHX8020", "A menu location's name is not one that a record can read as a field",
		"Rename `{location}` to `{example}`");

	public static final MenuLocationTwice = entry1("WPHX8021", "A theme declares one menu location twice",
		"Remove the second `MenuLocations.of(\"{location}\", ...)`");

	public static final MenuLocationOutsideList = entry0("WPHX8022", "`MenuLocations.of` is called outside the `menus` of `WordPress.theme`",
		"Move this `MenuLocations.of` call into the `menus` array of `WordPress.theme`");

	public static final ThemeSupportForm = entry2("WPHX8023", "An entry of a theme's `supports` is not a `ThemeSupport` constructor",
		"Replace `{written}` with one of {choice}");

	public static final MenuFallbackForm = entry1("WPHX8024", "A menu location's fallback is not a `MenuFallback` constructor",
		"Rename `{written}` to `PageList`, or leave `fallback` out");

	public static final MenuDescription = entry1("WPHX8025", "A menu location's description is not one line of text that Appearance > Menus can show",
		"Change the description to `{example}`");

	public static final MenuLocationUndeclared = entry2("WPHX8026", "A site record reads a menu location that `menus` does not declare",
		"Declare it in `menus` as `MenuLocations.of(\"{location}\", \"{description}\")`, or remove it");

	public static final ThemeSupportTwice = entry1("WPHX8027", "A theme's `supports` lists one support twice", "Remove the second `{support}`");

	public static final ExternalTemplatePath = entry1("WPHX8028", "The path of an external template is not a `.php` file in one of the project's asset roots",
		"Set the path to a `.php` file in an asset root (`assets/` by default; `paths.assetRoots` in `wordpress-hx.json` lists them), such as `{example}`");

	public static final ExternalTemplateMissing = entry1("WPHX8029", "The path of an external template names no file of the project",
		"Create `{path}`, or correct the path");

	public static final ExternalTemplateOutsideProject = entry1("WPHX8030", "The path of an external template is outside the project",
		"Copy the file into an asset root, such as `{example}`");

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
