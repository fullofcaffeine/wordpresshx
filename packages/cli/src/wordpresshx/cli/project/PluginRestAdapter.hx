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
		that returns `Null<Record>` answers 404 for null. A Haxe result that
		does not match its record (for example null from a handler that does
		not return `Null<Record>`) answers 500. Only exact values reach the
		typed Haxe method and the JSON response.

		The handler's settings parameters, after its path values, are not read
		from the request: the adapter passes each one the settings object that
		`settingsObject` builds from the stored settings.
	**/
	public static function handlerMethod(plan:PluginPlan, handler:PluginRouteHandler, privateClass:String,
			settingsObject:PluginSettingsParameter->PhpExpr):PhpMethod {
		final source = PluginPhpTarget.source(handler.location);
		final call = PhpStaticCall("\\" + privateClass, handler.methodName,
			PluginHookAdapter.callArguments(handler.parameters, handler.settings, settingsObject));
		final pathParameters = handler.parameters;
		// The private runtime documents a Null<Record> method as returning an object, so a
		// test for null would be always false to PHPStan; the (array) result is empty only for null.
		final result:Array<PhpStmt> = handler.nullable ? [
			PhpLocal("record", PhpCastArray(call)),
			PhpComment(NULL_RECORD),
			PhpIf(PhpBinop("===", PhpLongArray([]), PhpVar("record")), [PhpReturn(error("wordpresshx_not_found", "Not found.", 404))])
		] : [PhpLocal("record", PhpCastArray(call))];
		final respond:Array<PhpStmt> = result.concat([
			PhpLocal("record", PhpLongArray([
				for (field in handler.response)
					entry(field.name, PhpNullCoalesce(PhpArrayRead(PhpVar("record"), PhpString(field.name)), PhpNull))
			])),
			PhpIf(allMatch([
				for (field in handler.response)
					{type: field.type, value: PhpArrayRead(PhpVar("record"), PhpString(field.name))}
			]),
				[PhpReturn(PhpNew("\\WP_REST_Response", [PhpVar("record"), PhpInt(200)]))]),
			PhpReturn(error("wordpresshx_invalid_response", "The route handler returned a value that does not match its declared record.", 500))
		]);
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
			handler.nullable ? "The typed record, a 404 error when the handler returns null, or an error when a value does not match its declared type." : "The typed record, or an error when a value does not match its declared type.");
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
