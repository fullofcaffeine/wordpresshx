package wordpresshx.cli.project;

import reflaxe.php.ir.PhpArrayEntry;
import reflaxe.php.ir.PhpDocParameter;
import reflaxe.php.ir.PhpDocType;
import reflaxe.php.ir.PhpExpr;
import reflaxe.php.ir.PhpIdentifier;
import reflaxe.php.ir.PhpMethod;
import reflaxe.php.ir.PhpMethodDoc;
import reflaxe.php.ir.PhpParameter;
import reflaxe.php.ir.PhpQualifiedName;
import reflaxe.php.ir.PhpStmt;
import reflaxe.php.ir.PhpType;
import reflaxe.php.ir.PhpVisibility;
import wordpress.hx.compiler.php.profile.WordPressHookKind;
import wordpress.hx.compiler.php.profile.WordPressHookRegistration;
import wordpresshx.plan.PhpTargetRules;
import wordpresshx.plan.PluginPlan;
import wordpresshx.plan.PluginPlanRules.RestRules;

using wordpresshx.cli.project.PluginPlanTools;

/**
	The abilities of a plugin's REST routes, for WordPress's Abilities API.

	WordPress 7.0 takes a category on `wp_abilities_api_categories_init` and
	an ability on `wp_abilities_api_init`, and on no other hook. Every
	ability is in one category, the plugin's own. The schemas come from the
	route's path values, query values, body and answer, so they cannot
	differ from what the route takes and gives.

	`WP_Ability::execute()` checks the input against the schema, then asks
	the permission, then calls the ability. It converts nothing: a `GET` run
	over REST gives every number as text. So the ability's method converts
	the input with the same schema, builds the request that the route would
	have got, and calls the route's own adapter method, which checks each
	value again and calls the typed Haxe function. An error of the route
	keeps its code.
**/
class PluginAbilityAdapter {
	static inline final INPUT = "input";
	static inline final REQUEST = "request";
	static inline final ANSWER = "answer";

	public static function registrations(plan:PluginPlan):Array<WordPressHookRegistration> {
		return abilities(plan).length == 0 ? [] : [
			new WordPressHookRegistration(Action, "wp_abilities_api_categories_init", id(PhpTargetRules.ABILITY_CATEGORY_METHOD), 10, 0),
			new WordPressHookRegistration(Action, "wp_abilities_api_init", id(PhpTargetRules.ABILITIES_METHOD), 10, 0)
		];
	}

	/** The public methods' logical signatures, in declaration order, for the private runtime manifest. */
	public static function signatures(plan:PluginPlan):Array<String> {
		final entries = abilities(plan);
		if (entries.length == 0) {
			return [];
		}
		final result = [
			PhpTargetRules.ABILITY_CATEGORY_METHOD + "():void",
			PhpTargetRules.ABILITIES_METHOD + "():void"
		];
		for (entry in entries) {
			result.push(PhpTargetRules.abilityMethod(entry.ability.name) + (takesInput(entry.route.handler) ? "(mixed)" : "()") + ":mixed");
		}
		for (capability in capabilities(entries)) {
			result.push(PhpTargetRules.abilityPermissionMethod(capability) + "():bool");
		}
		return result;
	}

	public static function methods(plan:PluginPlan):Array<PhpMethod> {
		final entries = abilities(plan);
		if (entries.length == 0) {
			return [];
		}
		final result = [category(plan), register(plan, entries)];
		for (entry in entries) {
			if (takesInput(entry.route.handler)) {
				result.push(inputMethod(entry));
			}
			result.push(run(entry));
		}
		for (capability in capabilities(entries)) {
			result.push(permission(plan, capability));
		}
		return result;
	}

	static function abilities(plan:PluginPlan):Array<RouteWithAbility> {
		final result = [];
		for (route in plan.routes) {
			final ability = route.ability;
			if (ability != null) {
				result.push({route: route, ability: ability});
			}
		}
		return result;
	}

	/** The capabilities that the abilities' routes require, each once, in route order. */
	static function capabilities(entries:Array<RouteWithAbility>):Array<String> {
		final result:Array<String> = [];
		for (entry in entries) {
			switch entry.route.permission {
				case RouteCapability(name) if (result.indexOf(name) < 0):
					result.push(name);
				case RouteCapability(_) | RoutePublic:
			}
		}
		return result;
	}

	/** Whether the route takes any value; WordPress calls an ability without an input schema with no argument. */
	static function takesInput(handler:PluginRouteHandler):Bool {
		return handler.parameters.length > 0 || handler.query != null || handler.body != null;
	}

	static function category(plan:PluginPlan):PhpMethod {
		return new PhpMethod(PhpPublic, true, false, id(PhpTargetRules.ABILITY_CATEGORY_METHOD), [], PluginPhpTarget.source(plan.location), PhpVoidType, [
			PhpExprStmt(PhpFunctionCall("\\wp_register_ability_category", [
				PhpString(plan.slug),
				PhpLongArray([
					entry("label", headerText(plan, plan.name)),
					entry("description", headerText(plan, plan.description))
				])
			]))
		], null,
			new PhpMethodDoc("Registers the category that holds the plugin's abilities.", []));
	}

	/** A text of the plugin header, translated unless it has a `%` that translation tools read as a placeholder: the author did not write it for `__()`. */
	static function headerText(plan:PluginPlan, text:String):PhpExpr {
		return RestRules.abilityTextProblem(text) == null ? translated(plan, text) : PhpString(text);
	}

	static function register(plan:PluginPlan, entries:Array<RouteWithAbility>):PhpMethod {
		return new PhpMethod(PhpPublic, true, false, id(PhpTargetRules.ABILITIES_METHOD), [], PluginPhpTarget.source(plan.location), PhpVoidType, [
			for (item in entries)
				PhpExprStmt(PhpFunctionCall("\\wp_register_ability", [
					PhpString(plan.slug + "/" + item.ability.name),
					PhpLongArray(declaration(plan, item))
				]))
		], null,
			new PhpMethodDoc("Registers an ability for each REST route that declares one.", []));
	}

	static function declaration(plan:PluginPlan, item:RouteWithAbility):Array<PhpArrayEntry> {
		final ability = item.ability;
		final route = item.route;
		final fields = [
			entry("label", translated(plan, ability.label)),
			entry("description", translated(plan, ability.description)),
			entry("category", PhpString(plan.slug))
		];
		if (takesInput(route.handler)) {
			fields.push(entry("input_schema", PhpStaticCall("self", PhpTargetRules.abilityInputMethod(ability.name), [])));
		}
		fields.push(entry("output_schema", PhpLongArray(schema(route.handler.response, false))));
		fields.push(entry("execute_callback", selfCallable(PhpTargetRules.abilityMethod(ability.name))));
		fields.push(entry("permission_callback", switch route.permission {
			case RoutePublic: PhpString("__return_true");
			case RouteCapability(name): selfCallable(PhpTargetRules.abilityPermissionMethod(name));
		}));
		final annotations = [];
		if (route.method == RouteGet) {
			annotations.push(entry("readonly", PhpBool(true)));
		}
		final destructive = ability.destructive;
		if (destructive != null) {
			annotations.push(entry("destructive", PhpBool(destructive)));
		}
		final idempotent = ability.idempotent;
		if (idempotent != null) {
			annotations.push(entry("idempotent", PhpBool(idempotent)));
		}
		final meta = [entry("show_in_rest", PhpBool(ability.showInRest))];
		if (annotations.length > 0) {
			meta.push(entry("annotations", PhpLongArray(annotations)));
		}
		if (ability.showInMcp) {
			meta.push(entry("mcp", PhpLongArray([entry("public", PhpBool(true))])));
		}
		fields.push(entry("meta", PhpLongArray(meta)));
		return fields;
	}

	/**
		One object that holds the path values, the query values and the body
		fields; no two of them share a name. Registration and the ability's
		method read the same schema.
	**/
	static function inputMethod(item:RouteWithAbility):PhpMethod {
		final handler = item.route.handler;
		final properties:Array<PhpArrayEntry> = [];
		final required:Array<String> = [];
		for (parameter in handler.parameters) {
			properties.push(entry(parameter.name, PhpLongArray(schema(ResponseValue(parameter.type), false))));
			required.push(parameter.name);
		}
		for (field in handler.query ?? []) {
			final value = schema(field.type, false);
			switch field.presence {
				case QueryRequired:
					required.push(field.name);
				case QueryOptional:
				case QueryDefault(DefaultString(text)):
					value.push(entry("default", PhpString(text)));
				case QueryDefault(DefaultInt(number)):
					value.push(entry("default", PhpInt(number)));
				case QueryDefault(DefaultBool(flag)):
					value.push(entry("default", PhpBool(flag)));
			}
			properties.push(entry(field.name, PhpLongArray(value)));
		}
		for (field in (handler.body ?? [])) {
			properties.push(entry(field.name, PhpLongArray(schema(field.type, field.optional))));
			if (!field.optional) {
				required.push(field.name);
			}
		}
		final fields = [
			entry("type", PhpString("object")),
			entry("properties", PhpLongArray(properties))
		];
		if (required.length > 0) {
			fields.push(entry("required", strings(required)));
		}
		fields.push(entry("additionalProperties", PhpBool(false)));
		if (required.length == 0) {
			// WordPress gives this input to a call that passes none.
			fields.push(entry("default", PhpLongArray([])));
		}
		return new PhpMethod(PhpPrivate, true, false, id(PhpTargetRules.abilityInputMethod(item.ability.name)), [], PluginPhpTarget.source(handler.location),
			PhpArrayType, [PhpReturn(PhpLongArray(fields))], null,
			new PhpMethodDoc("The input of the ability " + item.ability.name + ".", [], PhpDocType.array(PhpDocType.string(), PhpDocType.mixed()),
				"A JSON schema."));
	}

	/** The JSON schema of a value that a route takes or answers; `nullable` admits null too. */
	static function schema(type:PluginResponse, nullable:Bool):Array<PhpArrayEntry> {
		return switch type {
			case ResponseValue(HookString) | ResponseRenderedContent | ResponseUrl:
				[typeEntry("string", nullable)];
			case ResponseValue(HookInt):
				[
					typeEntry("integer", nullable),
					entry("minimum", PhpInt(-2147483648)),
					entry("maximum", PhpInt(2147483647))
				];
			case ResponseValue(HookBool):
				[typeEntry("boolean", nullable)];
			case ResponseValue(HookVoid | HookWpPost | HookMarkup):
				throw new wordpresshx.cli.CliFailure("WPHX5200", "a value of an ability must be a String, an Int or a Bool", 5, "private-php-emission");
			case ResponseStringEnum(values):
				[
					typeEntry("string", nullable),
					entry("enum", constants([for (value in values) PhpString(value)], nullable))
				];
			case ResponseIntEnum(values):
				[
					typeEntry("integer", nullable),
					entry("enum", constants([for (value in values) PhpInt(value)], nullable))
				];
			case ResponseRecord(fields):
				[
					typeEntry("object", nullable),
					entry("properties", PhpLongArray([for (field in fields) entry(field.name, PhpLongArray(schema(field.type, false)))])),
					entry("required", strings([for (field in fields) field.name])),
					entry("additionalProperties", PhpBool(false))
				];
			case ResponseList(item):
				[typeEntry("array", nullable), entry("items", PhpLongArray(schema(item, false)))];
		};
	}

	/**
		Statements that refuse text or a keyed array where the route takes a
		JSON list, before WordPress converts the input: it would split the
		text `shop, food` into two items and drop the keys. `value` has
		passed the schema, and `depth` numbers the variables of nested values.
	**/
	static function listChecks(type:PluginResponse, value:PhpExpr, refused:PhpStmt, depth:Int):Array<PhpStmt> {
		if (!PluginRestAdapter.containsList(type)) {
			return [];
		}
		final name = "sent_" + depth;
		final sent = PhpVar(name);
		return switch type {
			case ResponseList(item):
				final checks = [
					PhpLocal(name, value),
					PhpIf(PhpBinop("||", PhpNot(PhpFunctionCall("\\is_array", [sent])), PhpBinop("!==", PhpFunctionCall("\\array_values", [sent]), sent)),
						[refused])
				];
				final element = "item_" + depth;
				final nested = listChecks(item, PhpVar(element), refused, depth + 1);
				nested.length == 0 ? checks : checks.concat([PhpForeach(sent, element, nested)]);
			case ResponseRecord(fields):
				final checks:Array<PhpStmt> = [PhpLocal(name, PhpCastArray(value))];
				for (field in fields) {
					for (statement in listChecks(field.type, PhpNullCoalesce(PhpArrayRead(sent, PhpString(field.name)), PhpNull), refused, depth + 1)) {
						checks.push(statement);
					}
				}
				checks;
			case ResponseValue(_) | ResponseStringEnum(_) | ResponseIntEnum(_) | ResponseRenderedContent | ResponseUrl: [];
		};
	}

	static function refused(name:String):PhpStmt {
		return PhpReturn(PhpNew("\\WP_Error", [
			PhpString("rest_invalid_param"),
			PhpString("Invalid parameter(s): " + name),
			PhpLongArray([entry("status", PhpInt(400))])
		]));
	}

	static function typeEntry(name:String, nullable:Bool):PhpArrayEntry {
		return entry("type", nullable ? strings([name, "null"]) : PhpString(name));
	}

	static function constants(values:Array<PhpExpr>, nullable:Bool):PhpExpr {
		return list(nullable ? values.concat([PhpNull]) : values);
	}

	static function run(item:RouteWithAbility):PhpMethod {
		final route = item.route;
		final handler = route.handler;
		final name = item.ability.name;
		final input = PhpVar(INPUT);
		final request = PhpVar(REQUEST);
		final body:Array<PhpStmt> = [];
		final lists = [
			for (field in (handler.body ?? []))
				if (PluginRestAdapter.containsList(field.type)) field
		];
		if (lists.length > 0) {
			body.push(PhpLocal("sent", PhpCastArray(input)));
		}
		for (field in lists) {
			final value = PhpNullCoalesce(PhpArrayRead(PhpVar("sent"), PhpString(field.name)), PhpNull);
			final given = PhpVar("given");
			final checks = field.optional ? [
				PhpLocal("given", value),
				PhpIf(PhpBinop("!==", PhpNull, given), listChecks(field.type, given, refused(field.name), 1))
			] : listChecks(field.type, value, refused(field.name), 1);
			for (statement in checks) {
				body.push(statement);
			}
		}
		if (takesInput(handler)) {
			body.push(PhpLocal(INPUT, PhpCastArray(PhpFunctionCall("\\rest_sanitize_value_from_schema", [
				input,
				PhpStaticCall("self", PhpTargetRules.abilityInputMethod(name), []),
				PhpString(INPUT)
			]))));
		}
		for (group in PluginRestClient.pathGroups(route.path)) {
			// WordPress runs the route only for a path whose value matches, whatever the case of its letters.
			final value = PhpArrayRead(input, PhpString(group.name));
			body.push(PhpIf(PhpBinop("!==", PhpInt(1), PhpFunctionCall("\\preg_match", [PhpString("@^(?:" + group.pattern + ")$@iD"), PhpCastString(value)])),
				[refused(group.name)]));
		}
		body.push(PhpLocal(REQUEST, PhpNew("\\WP_REST_Request", [PhpString((route.method : String))])));
		if (handler.parameters.length > 0) {
			body.push(call("set_url_params", chosen([for (parameter in handler.parameters) parameter.name])));
		}
		final query = handler.query;
		if (query != null) {
			body.push(call("set_query_params", chosen([for (field in query) field.name])));
		}
		final fields = handler.body;
		if (fields != null) {
			body.push(PhpExprStmt(PhpMethodCall(request, "set_header", [PhpString("content-type"), PhpString("application/json")])));
			// The route reads null for an optional field as it reads one left out; every field is written, so PHP never encodes an empty list.
			body.push(call("set_body", PhpCastString(PhpFunctionCall("\\wp_json_encode", [
				PhpLongArray([
					for (field in fields) {
						final value = PhpArrayRead(input, PhpString(field.name));
						entry(field.name, field.optional ? PhpNullCoalesce(value, PhpNull) : value);
					}
				])
			]))));
		}
		body.push(PhpLocal(ANSWER, PhpStaticCall("self", handler.methodName, [request])));
		body.push(PhpReturn(PhpTernary(PhpInstanceOf(PhpVar(ANSWER), "\\WP_Error"), PhpVar(ANSWER), PhpMethodCall(PhpVar(ANSWER), "get_data", []))));
		final parameters = takesInput(handler) ? [PhpParameter.named(id(INPUT))] : [];
		final documentation = new PhpMethodDoc("Runs the ability " + name + " with " + handler.identity() + ", as its REST route does.",
			takesInput(handler) ? [
				new PhpDocParameter(id(INPUT), PhpDocType.mixed(), "The input, which WordPress has checked against the schema.")
			] : [], PhpDocType.mixed(), "The route's answer, or its error.");
		return new PhpMethod(PhpPublic, true, false, id(PhpTargetRules.abilityMethod(name)), parameters, PluginPhpTarget.source(handler.location), null, body,
			null, documentation);
	}

	/** The route's own permission check, which asks nothing of the request. */
	static function permission(plan:PluginPlan, capability:String):PhpMethod {
		return new PhpMethod(PhpPublic, true, false, id(PhpTargetRules.abilityPermissionMethod(capability)), [], PluginPhpTarget.source(plan.location),
			PhpBoolType, [
				PhpReturn(PhpStaticCall("self", PhpTargetRules.permissionMethod(capability), [PhpNew("\\WP_REST_Request", [])]))
			], null,
			new PhpMethodDoc("Allows an ability when the REST route's own check for the " + capability + " capability does.", []));
	}

	/** `$request->method( value );` */
	static function call(method:String, value:PhpExpr):PhpStmt {
		return PhpExprStmt(PhpMethodCall(PhpVar(REQUEST), method, [value]));
	}

	/** The values of the input that have these names. */
	static function chosen(names:Array<String>):PhpExpr {
		return PhpFunctionCall("\\array_intersect_key", [PhpVar(INPUT), PhpLongArray([for (name in names) entry(name, PhpBool(true))])]);
	}

	static function strings(values:Array<String>):PhpExpr {
		return list([for (value in values) PhpString(value)]);
	}

	static function list(values:Array<PhpExpr>):PhpExpr {
		return PhpLongArray([for (value in values) {key: null, value: value}]);
	}

	static function selfCallable(method:String):PhpExpr {
		return PhpCallableArray(PhpClassConst("self", "class"), id(method));
	}

	static function translated(plan:PluginPlan, text:String):PhpExpr {
		return PhpFunctionCall("\\__", [PhpString(text), PhpString(plan.slug)]);
	}

	static function entry(key:String, value:PhpExpr):PhpArrayEntry {
		return {key: PhpString(key), value: value};
	}

	static function id(value:String):PhpIdentifier {
		return PhpIdentifier.named(value);
	}
}

private typedef RouteWithAbility = {
	final route:PluginRoute;
	final ability:PluginAbility;
}
