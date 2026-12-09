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
import reflaxe.php.ir.PhpSourceRange;
import reflaxe.php.ir.PhpStmt;
import reflaxe.php.ir.PhpType;
import reflaxe.php.ir.PhpVisibility;
import wordpress.hx.compiler.php.profile.WordPressRestArgument;
import wordpress.hx.compiler.php.profile.WordPressRestPermission;
import wordpress.hx.compiler.php.profile.WordPressRestRouteRegistration;
import wordpresshx.plan.PhpTargetRules;
import wordpresshx.plan.PluginPlan;

using wordpresshx.cli.project.PluginPlanTools;

/** Native public adapter methods and registrations for typed Haxe REST routes. */
class PluginRestAdapter {
	/**
		One public static adapter method per route handler: the route `callback`.

		Each parameter is read from the matched path only
		(`get_url_params()`): `get_param()` would prefer a query-string or JSON
		value with the same name and bypass the route pattern. WordPress has
		already checked each path value against its schema type and converted
		it before this method runs. The adapter checks each value again, because
		another plugin can call the method directly or change the request. A
		path value of another type, or a string that is not valid UTF-8,
		answers 400, as WordPress does for an invalid parameter. A handler
		that returns `Null<Record>` answers 404 for null. The adapter rebuilds
		the result as plain PHP arrays, field by field and item by item, from
		the Haxe values that the private runtime returns (an anonymous
		structure, read through `(array)`, and the runtime's `Array_hx`, read
		through `->arr`). A result that does not match its declared type at
		any depth (for example null from a handler that does not return
		`Null<Record>`, null for an `Array`, or a value of an enum abstract
		that is not one of its constants) answers 500. Only exact values reach the typed Haxe
		method and the JSON response, and only the declared fields reach the
		response.

		The handler's settings parameters, after its path values, are not read
		from the request: the adapter passes each one the settings object that
		`settingsObject` builds from the stored settings.
	**/
	public static function handlerMethod(plan:PluginPlan, handler:PluginRouteHandler, privateClass:String->String,
			settingsObject:PluginSettingsParameter->PhpExpr):PhpMethod {
		final source = PluginPhpTarget.source(handler.location);
		final call = PhpStaticCall("\\" + privateClass(handler.className), handler.methodName,
			PluginHookAdapter.callArguments(handler.parameters, handler.settings, settingsObject));
		final pathParameters = handler.parameters;
		final isRecord = switch handler.response {
			case ResponseRecord(_): true;
			case ResponseValue(_) | ResponseStringEnum(_) | ResponseIntEnum(_) | ResponseList(_): false;
		};
		if (handler.nullable && !isRecord) {
			throw new wordpresshx.cli.CliFailure("WPHX5200", "only a route handler that returns a record may return null", 6, "private-php-emission");
		}
		final top = PhpVar(isRecord ? "record" : "result");
		final result:Array<PhpStmt> = [assign(top, isRecord ? PhpCastArray(call) : call)];
		if (handler.nullable) {
			// The private runtime documents a Null<Record> method as returning an object, so a
			// test for null would be always false to PHPStan; the (array) result is empty only for null.
			result.push(PhpComment(NULL_RECORD));
			result.push(PhpIf(PhpBinop("===", PhpLongArray([]), top), [PhpReturn(error("wordpresshx_not_found", "Not found.", 404))]));
		}
		final converted = convert(handler.response, top, true, 1, null, invalidResponse());
		final success = PhpReturn(PhpNew("\\WP_REST_Response", [top, PhpInt(200)]));
		final respond:Array<PhpStmt> = result.concat(converted.prepare).concat(switch converted.check {
			case null: [success];
			case check: [PhpIf(check, [success]), PhpReturn(invalidResponse())];
		});
		final body:Array<PhpStmt> = if (pathParameters.length == 0) {
			[PhpUnset(PhpVar("request"))].concat(respond);
		} else {
			final reads:Array<PhpStmt> = [
				for (parameter in pathParameters)
					PhpLocal(parameter.name,
						PhpNullCoalesce(PhpArrayRead(PhpMethodCall(PhpVar("request"), "get_url_params", []), PhpString(parameter.name)), PhpNull))
			];
			var valid = allMatch([
				for (parameter in pathParameters)
					{type: parameter.type, value: PhpVar(parameter.name)}
			]);
			for (parameter in pathParameters) {
				if (parameter.type == HookString) {
					valid = PhpBinop("&&", valid, PhpFunctionCall("\\wp_is_valid_utf8", [PhpVar(parameter.name)]));
				}
			}
			reads.concat([
				PhpIf(valid, respond),
				PhpReturn(error("rest_invalid_param", "Invalid parameter(s): " + [for (parameter in pathParameters) parameter.name].join(", "), 400))
			]);
		};
		final documentation = new PhpMethodDoc("Serves REST requests with " + handler.identity() + ".", [
			new PhpDocParameter(id("request"), requestDocType(), "The matched REST request; WordPress has validated its route arguments.")
		],
			PhpDocType.union([named("\\WP_REST_Response"), named("\\WP_Error")]),
			handler.nullable ? "The typed result, a 404 error when the handler returns null, or an error when a value does not match its declared type." : "The typed result, or an error when a value does not match its declared type.");
		return new PhpMethod(PhpPublic, true, false, id(handler.methodName), [requestParameter()], source, null, body, null, documentation);
	}

	/** Why an empty array means that a `Null<Record>` handler returned null. */
	static inline final NULL_RECORD = "(array) null is an empty array, and a record always has fields: the handler returned null.";

	/** The `permission_callback` for one capability, shared by every route that requires it. */
	public static function permissionMethod(capability:String, source:PhpSourceRange):PhpMethod {
		final documentation = new PhpMethodDoc("Allows the request when the current user has the " + capability + " capability.", [
			new PhpDocParameter(id("request"), requestDocType(), "The matched REST request; this check does not read it.")
		]);
		return new PhpMethod(PhpPublic, true, false, id(PhpTargetRules.permissionMethod(capability)), [requestParameter()], source, PhpBoolType, [
			PhpUnset(PhpVar("request")),
			PhpReturn(PhpFunctionCall("\\current_user_can", [PhpString(capability)]))
		], null, documentation);
	}

	/** The native `register_rest_route` registration; its `args` follow the order of the path's named groups. */
	public static function registration(route:PluginRoute):WordPressRestRouteRegistration {
		final permission = switch route.permission {
			case RoutePublic: PublicRoute;
			case RouteCapability(name): PermissionMethod(id(PhpTargetRules.permissionMethod(name)));
		};
		final args = [
			for (group in route.groups())
				new WordPressRestArgument(group, switch route.parameter(group).type {
					case HookInt: RestInt32;
					case HookString: RestString;
					case HookBool | HookVoid | HookMarkup: throw new wordpresshx.cli.CliFailure("WPHX5200", "REST route parameters must be Int or String", 6,
							"private-php-emission");
				})
		];
		return new WordPressRestRouteRegistration(route.namespace, route.path, Readable, id(route.handler.methodName), permission, args);
	}

	/** The signature the private runtime manifest records for one handler adapter. */
	public static function handlerSignature(handler:PluginRouteHandler):String {
		return handler.methodName + "(WP_REST_Request):WP_REST_Response|WP_Error";
	}

	/** The signature the private runtime manifest records for one permission adapter. */
	public static function permissionSignature(capability:String):String {
		return PhpTargetRules.permissionMethod(capability) + "(WP_REST_Request):bool";
	}

	/** The class of a Haxe `Array` in the private runtime, relative to its prefix. */
	public static inline final ARRAY_CLASS = "Array_hx";

	/**
		Statements that turn the Haxe value in `target` into the JSON-ready PHP
		value of `type` in place, returning `failure` (an answer of 500 for a
		route) where a nested value does not match, and the check that the
		remaining scalar values must pass,
		appended to `chain` so that it prints as one flat `&&` list (null when
		everything is checked already). A record is read with `(array)`
		unless `read` says the caller already did. An array, at the top or
		nested, is read through `haxe_items`, which returns the items of the
		runtime's `Array_hx` and null for any other value, such as null from a
		handler that returns `Array<T>` without null safety; the items are
		converted into a new PHP list. `depth` numbers the variables of nested
		arrays.
	**/
	public static function convert(type:PluginResponse, target:PhpExpr, read:Bool, depth:Int, chain:Null<PhpExpr>,
			failure:PhpExpr):{prepare:Array<PhpStmt>, check:Null<PhpExpr>} {
		return switch type {
			case ResponseValue(value):
				{prepare: [], check: PluginHookAdapter.typeCheck(chain, value, target)};
			case ResponseStringEnum(values):
				{prepare: [], check: and(chain, oneOf(target, [for (value in values) PhpString(value)]))};
			case ResponseIntEnum(values):
				{prepare: [], check: and(chain, oneOf(target, [for (value in values) PhpInt(value)]))};
			case ResponseRecord(fields):
				final prepare:Array<PhpStmt> = read ? [] : [assign(target, PhpCastArray(target))];
				prepare.push(assign(target, PhpLongArray([
					for (field in fields)
						entry(field.name, PhpNullCoalesce(PhpArrayRead(target, PhpString(field.name)), PhpNull))
				])));
				var check = chain;
				for (field in fields) {
					final converted = convert(field.type, PhpArrayRead(target, PhpString(field.name)), false, depth, check, failure);
					for (statement in converted.prepare) {
						prepare.push(statement);
					}
					check = converted.check;
				}
				{prepare: prepare, check: check};
			case ResponseList(item):
				final suffix = depth == 1 ? "" : "_" + depth;
				final items = PhpVar("items" + suffix);
				final list = PhpVar("list" + suffix);
				final element = PhpVar("item" + suffix);
				final converted = convert(item, element, false, depth + 1, null, failure);
				final loop:Array<PhpStmt> = converted.prepare.copy();
				final itemCheck = converted.check;
				if (itemCheck != null) {
					final grouped = switch itemCheck {
						case PhpParenthesized(_): itemCheck;
						case _: PhpParenthesized(itemCheck);
					};
					loop.push(PhpIf(PhpNot(grouped), [PhpReturn(failure)]));
				}
				loop.push(PhpAssign(PhpArrayAppend(list), element));
				{
					prepare: [
						PhpLocal("items" + suffix, PhpStaticCall("self", PhpTargetRules.ITEMS_METHOD, [target])),
						PhpIf(PhpBinop("===", PhpNull, items), [PhpReturn(failure)]),
						PhpLocal("list" + suffix, PhpLongArray([])),
						PhpForeach(items, "item" + suffix, loop),
						assign(target, list)
					],
					check: chain
				};
		};
	}

	/** Whether a route of the plan answers an array somewhere, or a loader returns one, so the adapter needs `haxe_items`. */
	public static function answersArrays(plan:PluginPlan):Bool {
		for (handler in plan.routeHandlers()) {
			if (containsList(handler.response)) {
				return true;
			}
		}
		for (loader in plan.loaders()) {
			if (containsList(loader.result)) {
				return true;
			}
		}
		return false;
	}

	public static function containsList(response:PluginResponse):Bool {
		return switch response {
			case ResponseValue(_) | ResponseStringEnum(_) | ResponseIntEnum(_): false;
			case ResponseList(_): true;
			case ResponseRecord(fields): Lambda.exists(fields, field -> containsList(field.type));
		};
	}

	/**
		`haxe_items`: the items of a Haxe `Array` from the private runtime,
		or null for any other value. Every array that a route answers is read
		through it, so a value that is not an `Array_hx`, such as null,
		answers 500 instead of reaching `->arr`.
	**/
	public static function itemsMethod(arrayClass:String, source:PhpSourceRange):PhpMethod {
		final value = PhpVar("value");
		final documentation = new PhpMethodDoc("The items of a Haxe Array from the private runtime, or null for any other value.", [
			new PhpDocParameter(id("value"), PhpDocType.mixed(), "A value that a route handler or a loader returned, or a part of it.")
		],
			PhpDocType.union([PhpDocType.array(PhpDocType.integer(), PhpDocType.mixed()), named("null")]),
			"The items, or null when the value is not a Haxe Array.");
		return new PhpMethod(PhpPrivate, true, false, id(PhpTargetRules.ITEMS_METHOD), [PhpParameter.named(id("value"))], source,
			PhpNullableType(PhpArrayType), [
				PhpReturn(PhpTernary(PhpInstanceOf(value, arrayClass), PhpObjectProperty(value, "arr"), PhpNull))
			], null, documentation);
	}

	/**
		`( 'light' === value || 'dark' === value )`: whether the value is one
		of an enum abstract's constants, as `\in_array()` in strict mode
		decides it. A strict comparison admits only a value of the constant's
		own PHP type, so the constants of an enum abstract over `String`
		admit no int and those of one over `Int` no numeric string.
	**/
	static function oneOf(value:PhpExpr, constants:Array<PhpExpr>):PhpExpr {
		var any:Null<PhpExpr> = null;
		for (constant in constants) {
			final same = PhpBinop("===", constant, value);
			any = any == null ? same : PhpBinop("||", any, same);
		}
		if (any == null) {
			throw new wordpresshx.cli.CliFailure("WPHX5200", "an enum abstract in a REST answer needs at least one constant", 6, "private-php-emission");
		}
		return constants.length == 1 ? any : PhpParenthesized(any);
	}

	static function and(chain:Null<PhpExpr>, check:PhpExpr):PhpExpr {
		return chain == null ? check : PhpBinop("&&", chain, check);
	}

	/** `$name = value;` for a variable, `target = value;` for an array element. */
	static function assign(target:PhpExpr, value:PhpExpr):PhpStmt {
		return switch target {
			case PhpVar(name): PhpLocal(name, value);
			case _: PhpAssign(target, value);
		};
	}

	static function invalidResponse():PhpExpr {
		return error("wordpresshx_invalid_response", "The route handler returned a value that does not match its declared type.", 500);
	}

	static function allMatch(values:Array<{type:PluginHookValue, value:PhpExpr}>):PhpExpr {
		var matches:Null<PhpExpr> = null;
		for (value in values) {
			matches = PluginHookAdapter.typeCheck(matches, value.type, value.value);
		}
		if (matches == null) {
			throw new wordpresshx.cli.CliFailure("WPHX5200", "a REST type check needs at least one value", 6, "private-php-emission");
		}
		return matches;
	}

	static function error(code:String, message:String, status:Int):PhpExpr {
		return PhpNew("\\WP_Error", [
			PhpString(code),
			PhpString(message),
			PhpLongArray([entry("status", PhpInt(status))])
		]);
	}

	static function requestParameter():PhpParameter {
		return PhpParameter.named(id("request"), PhpNamedType(PhpQualifiedName.parse("\\WP_REST_Request")));
	}

	static function requestDocType():PhpDocType {
		return named("\\WP_REST_Request");
	}

	static function named(name:String):PhpDocType {
		return PhpDocType.named(PhpQualifiedName.parse(name));
	}

	static function entry(key:String, value:PhpExpr):PhpArrayEntry {
		return {key: PhpString(key), value: value};
	}

	static function id(value:String):PhpIdentifier {
		return PhpIdentifier.named(value);
	}
}
