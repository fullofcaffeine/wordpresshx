package wordpress.hx.compiler.php.profile;

import reflaxe.php.ir.PhpArrayEntry;
import reflaxe.php.ir.PhpClass;
import reflaxe.php.ir.PhpClassKind;
import reflaxe.php.ir.PhpDeclaration;
import reflaxe.php.ir.PhpExpr;
import reflaxe.php.ir.PhpFile;
import reflaxe.php.ir.PhpIdentifier;
import reflaxe.php.ir.PhpMethod;
import reflaxe.php.ir.PhpStmt;
import reflaxe.php.ir.PhpType;
import reflaxe.php.ir.PhpVisibility;
import wordpress.hx.compiler.php.profile.WordPressRestMethod.WordPressRestMethodTools;

/** Native hook/REST/block/export emitter for the exact wp70-release profile. **/
class Wp70PublicAdapterProfile {
	final printer:WordPressPhpPrinter;
	final bootstrap:Wp70PhpProfile;

	public function new() {
		printer = new WordPressPhpPrinter();
		bootstrap = new Wp70PhpProfile();
	}

	public function emitPlugin(plan:WordPressPublicAdapterPlan):WordPressPublicAdapterArtifact {
		if (plan == null || plan.plugin.profileId != "wp70-release") {
			throw "Wp70PublicAdapterProfile requires an exact wp70-release adapter plan";
		}
		final activationMethod = plan.activationCallback;
		final activation = activationMethod == null ? null : new WordPressPluginActivationCallback(plan.adapterQualifiedName, activationMethod);
		final base = bootstrap.emitPlugin(plan.plugin, activation);
		final methods = plan.methods;
		if (plan.restRoutes.length > 0) {
			methods.push(registrationMethod("registerRestRoutes", restRegistrationBody(plan), plan));
		}
		if (plan.blocks.length > 0) {
			methods.push(registrationMethod("registerBlocks", blockRegistrationBody(plan), plan));
		}
		final adapterClass = new PhpClass(PhpClassKindClass, plan.className, plan.source, null, [], plan.properties, methods, plan.semanticNodeId);
		final adapterFile = new PhpFile(plan.adapterPath, plan.plugin.namespace, true, [PhpClassDeclaration(adapterClass)]);
		final registrationFile = new PhpFile(plan.registrationPath, null, true, [], registrationStatements(plan));
		final autoloadFile = new PhpFile(plan.plugin.autoloadPath, null, true, [], [
			includeRelative("/Bootstrap.php"),
			includeRelative("/" + plan.className.value + ".php"),
			includeRelative("/register-adapters.php")
		]);

		return new WordPressPublicAdapterArtifact(plan, [
			new WordPressPublicAdapterFile("plugin-root", base.file(plan.plugin.rootPath).rendered),
			new WordPressPublicAdapterFile("bootstrap", base.file(plan.plugin.bootstrapPath).rendered),
			new WordPressPublicAdapterFile("autoload", printer.print(autoloadFile)),
			new WordPressPublicAdapterFile("adapter-class", printer.print(adapterFile)),
			new WordPressPublicAdapterFile("registrations", printer.print(registrationFile))
		]);
	}

	static function includeRelative(path:String):PhpStmt {
		return PhpRequireOnce(PhpBinop(".", PhpMagicConst("__DIR__"), PhpString(path)));
	}

	static function registrationMethod(name:String, body:Array<PhpStmt>, plan:WordPressPublicAdapterPlan):PhpMethod {
		final semanticNodeId = plan.semanticNodeId == null ? null : plan.semanticNodeId + ":synthesized:" + name.toLowerCase();
		return new PhpMethod(PhpPublic, true, false, id(name), [], plan.source, PhpVoidType, body, semanticNodeId);
	}

	static function restRegistrationBody(plan:WordPressPublicAdapterPlan):Array<PhpStmt> {
		final body:Array<PhpStmt> = [];
		for (route in plan.restRoutes) {
			final options = [
				entry("methods", methods(route.method)),
				entry("callback", selfCallable(route.callback)),
				entry("permission_callback", permissionCallable(route.permission))
			];
			final args = route.args;
			if (args.length > 0) {
				options.push(entry("args", PhpLongArray([for (argument in args) entry(argument.name, argumentSchema(argument))])));
			}
			body.push(PhpExprStmt(PhpFunctionCall("\\register_rest_route", [PhpString(route.namespace), PhpString(route.route), PhpLongArray(options)])));
		}
		return body;
	}

	/** A `WP_REST_Server` method constant, such as `\WP_REST_Server::READABLE`, or the method's name, such as `'PUT'`. **/
	static function methods(method:WordPressRestMethod):PhpExpr {
		final name = WordPressRestMethodTools.constantName(method);
		return WordPressRestMethodTools.isServerConstant(method) ? PhpClassConst("\\WP_REST_Server", name) : PhpString(name);
	}

	/** WordPress's documented public choice is the core `__return_true` helper; every other route names an adapter method. **/
	static function permissionCallable(permission:WordPressRestPermission):PhpExpr {
		return switch permission {
			case PublicRoute: PhpString("__return_true");
			case PermissionMethod(method): selfCallable(method);
		};
	}

	/**
		The argument's JSON schema: its `type`, the bounds of an `Int` or the
		values of an `enum`, then `required` or `default`. With a `type` and
		no `sanitize_callback`, WordPress runs `rest_parse_request_arg`, which
		answers 400 `rest_invalid_param` for a value outside the schema and
		converts the accepted value before the permission and route callbacks
		run. `has_valid_params` answers 400 `rest_missing_callback_param` for
		a `required` argument that the request leaves out, and
		`match_request_to_handler` gives the request each `default`.
	**/
	static function argumentSchema(argument:WordPressRestArgument):PhpExpr {
		final schema = switch argument.type {
			case RestInt32: [
					entry("type", PhpString("integer")),
					entry("minimum", PhpInt(WordPressRestArgument.INT32_MINIMUM)),
					entry("maximum", PhpInt(WordPressRestArgument.INT32_MAXIMUM))
				];
			case RestString: [entry("type", PhpString("string"))];
			case RestBoolean: [entry("type", PhpString("boolean"))];
			case RestStringEnum(values): [
					entry("type", PhpString("string")),
					entry("enum", PhpLongArray([for (value in values) {key: null, value: PhpString(value)}]))
				];
			case RestIntEnum(values): [
					// The bounds too: rest_is_integer accepts "1e400", which rest_validate_enum compares as (int) 0.
					entry("type", PhpString("integer")),
					entry("minimum", PhpInt(WordPressRestArgument.INT32_MINIMUM)),
					entry("maximum", PhpInt(WordPressRestArgument.INT32_MAXIMUM)),
					entry("enum", PhpLongArray([
						for (value in values)
							{
								key: null,
								value: PhpInt(value)
							}
					]))
				];
		};
		switch argument.presence {
			case RestOptional:
			case RestRequired:
				schema.push(entry("required", PhpBool(true)));
			case RestDefaultString(value):
				schema.push(entry("default", PhpString(value)));
			case RestDefaultInt(value):
				schema.push(entry("default", PhpInt(value)));
			case RestDefaultBool(value):
				schema.push(entry("default", PhpBool(value)));
		}
		return PhpLongArray(schema);
	}

	static function blockRegistrationBody(plan:WordPressPublicAdapterPlan):Array<PhpStmt> {
		final body:Array<PhpStmt> = [];
		for (block in plan.blocks) {
			// The adapter class lives in includes/, so a block.json directory is one level up.
			final arguments:Array<PhpExpr> = [
				block.metadataDirectory == null ? PhpString(block.blockName) : PhpBinop(".", PhpMagicConst("__DIR__"),
					PhpString("/../" + block.metadataDirectory))
			];
			final renderCallback = block.renderCallback;
			if (renderCallback != null) {
				arguments.push(PhpLongArray([entry("render_callback", selfCallable(renderCallback))]));
			}
			body.push(PhpExprStmt(PhpFunctionCall("\\register_block_type", arguments)));
		}
		return body;
	}

	/** The hook registrations. A request for the file's own URL loads no WordPress, so it ends before the first one. **/
	static function registrationStatements(plan:WordPressPublicAdapterPlan):Array<PhpStmt> {
		final statements:Array<PhpStmt> = [
			PhpIf(PhpNot(PhpFunctionCall("defined", [PhpString("ABSPATH")])), [PhpReturnVoid])
		];
		for (hook in plan.hooks) {
			final registration = hook.kind == Action ? "\\add_action" : "\\add_filter";
			statements.push(PhpExprStmt(PhpFunctionCall(registration, [
				PhpString(hook.hookName),
				classCallable(plan.absoluteAdapterClass, hook.callback),
				PhpInt(hook.priority),
				PhpInt(hook.acceptedArgs)
			])));
		}
		if (plan.restRoutes.length > 0) {
			statements.push(PhpExprStmt(PhpFunctionCall("\\add_action", [
				PhpString("rest_api_init"),
				classCallable(plan.absoluteAdapterClass, id("registerRestRoutes")),
				PhpInt(10),
				PhpInt(0)
			])));
		}
		if (plan.blocks.length > 0) {
			statements.push(PhpExprStmt(PhpFunctionCall("\\add_action", [
				PhpString("init"),
				classCallable(plan.absoluteAdapterClass, id("registerBlocks")),
				PhpInt(10),
				PhpInt(0)
			])));
		}
		return statements;
	}

	static function selfCallable(method:PhpIdentifier):PhpExpr {
		return PhpCallableArray(PhpClassConst("self", "class"), method);
	}

	static function classCallable(className:String, method:PhpIdentifier):PhpExpr {
		return PhpCallableArray(PhpClassConst(className, "class"), method);
	}

	static function entry(key:String, value:PhpExpr):PhpArrayEntry {
		return {key: PhpString(key), value: value};
	}

	static function id(value:String):PhpIdentifier {
		return PhpIdentifier.named(value);
	}
}
