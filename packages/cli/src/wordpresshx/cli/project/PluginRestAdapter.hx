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
import wordpress.hx.compiler.php.profile.WordPressRestMethod;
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

		A handler that takes query values gets them first (`readQuery`), then
		a handler that takes a JSON body gets it decoded (`decodeBody`),
		before the path values are read, each as the record that the private
		runtime builds for a Haxe anonymous structure; a query value or a
		body that does not match its record answers 400.

		The handler's settings parameters, after its path values, its query
		values and its body, are not read from the request: the adapter passes
		each one the settings object that `settingsObject` builds from the
		stored settings.
	**/
	public static function handlerMethod(plan:PluginPlan, handler:PluginRouteHandler, privateClass:String->String,
			settingsObject:PluginSettingsParameter->PhpExpr):PhpMethod {
		final source = PluginPhpTarget.source(handler.location);
		final query = handler.query;
		final body = handler.body;
		final arguments:Array<PhpExpr> = [for (parameter in handler.parameters) PhpVar(parameter.name)];
		if (query != null) {
			arguments.push(PhpVar(QUERY));
		}
		if (body != null) {
			arguments.push(PhpVar(BODY));
		}
		for (parameter in handler.settings) {
			arguments.push(settingsObject(parameter));
		}
		final call = PhpStaticCall("\\" + privateClass(handler.className), handler.methodName, arguments);
		final pathParameters = handler.parameters;
		final isRecord = switch handler.response {
			case ResponseRecord(_): true;
			case ResponseValue(_) | ResponseStringEnum(_) | ResponseIntEnum(_) | ResponseRenderedContent | ResponseUrl | ResponseList(_): false;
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
		final converted = convert(handler.response, top, true, 1, null, invalidResponse(), "");
		final success = PhpReturn(PhpNew("\\WP_REST_Response", [top, PhpInt(200)]));
		final respond:Array<PhpStmt> = result.concat(converted.prepare).concat(switch converted.check {
			case null: [success];
			case check: [PhpIf(check, [success]), PhpReturn(invalidResponse())];
		});
		final decoded:Array<PhpStmt> = (query == null ? [] : readQuery(query, body != null,
			privateClass)).concat(body == null ? [] : decodeBody(body, privateClass));
		final statements:Array<PhpStmt> = decoded.concat(if (pathParameters.length == 0) {
			decoded.length == 0 ? [PhpUnset(PhpVar("request"))].concat(respond) : respond;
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
		});
		final documentation = new PhpMethodDoc("Serves REST requests with " + handler.identity() + ".", [
			new PhpDocParameter(id("request"), requestDocType(), "The matched REST request; WordPress has validated its route arguments.")
		],
			PhpDocType.union([named("\\WP_REST_Response"), named("\\WP_Error")]),
			handler.nullable ? "The typed result, a 404 error when the handler returns null, or an error when a value does not match its declared type." : "The typed result, or an error when a value does not match its declared type.");
		return new PhpMethod(PhpPublic, true, false, id(handler.methodName), [requestParameter()], source, null, statements, null, documentation);
	}

	/** The adapter variable that holds the JSON body: the decoded array, then the record that the handler takes. */
	static inline final BODY = "body";

	/** The adapter variable that holds the query values: the request's, then the declared ones, then the record that the handler takes. */
	static inline final QUERY = "query";

	/**
		Statements that read the query values of the request into `$query`,
		the record that the handler takes, or return a 400 `WP_Error`.

		WordPress checks every value whose name the route registers, from
		any source: a JSON or form body's too. So, for a handler that takes
		no body, a body that holds a declared name answers
		`rest_invalid_param` that names it: the handler reads the query
		string only, and `{"force":true}` would otherwise reach it as the
		default `false`. (A handler that takes a body refuses the name as a
		field its record does not declare.)

		The values come from the query string only
		(`WP_REST_Request::get_query_params`), after WordPress has checked
		and converted them with the route's `args` schema, so an `Int` is a
		PHP int and a `Bool` a PHP bool. `get_param()` would also return a
		value of the same name from a JSON or form body, which WordPress's
		own required check accepts too. Names that the record does not
		declare, such as WordPress's own `_fields` or a client's cache
		buster, are not read. A value left out, or null, becomes the field's
		default, or null for an optional field; a required field left out
		answers `rest_missing_callback_param` that names every one, in
		declaration order, as WordPress does. Then each value must have its
		field's type, as WordPress's schema converts it, and a `String` must
		be valid UTF-8, as a path value's is: another value, such as text
		that another plugin put there or that the schema did not convert,
		answers `rest_invalid_param` that names it. The record is the private
		runtime's anonymous structure (`HxAnon`) with exactly the declared
		fields, in declaration order.
	**/
	static function readQuery(fields:Array<PluginQueryField>, takesBody:Bool, privateClass:String->String):Array<PhpStmt> {
		final query = PhpVar(QUERY);
		final request = PhpVar("request");
		final statements:Array<PhpStmt> = takesBody ? [] : [
			PhpLocal("sent", PhpFunctionCall("\\array_keys", [
				PhpFunctionCall("\\array_intersect_key", [
					PhpFunctionCall("\\array_merge", [
						PhpCastArray(PhpMethodCall(request, "get_json_params", [])),
						PhpCastArray(PhpMethodCall(request, "get_body_params", []))
					]),
					declaredKeys([for (field in fields) field.name])
				])
			])),
			PhpIf(PhpBinop("!==", PhpLongArray([]), PhpVar("sent")), [
				PhpReturn(namedError("rest_invalid_param", "Query value(s) sent in the request body: ", "sent", false, ". Send them in the query string."))
			])
		];
		for (statement in [
			PhpLocal(QUERY, PhpMethodCall(request, "get_query_params", [])),
			PhpLocal(QUERY, PhpLongArray([
				for (field in fields)
					entry(field.name, PhpNullCoalesce(PhpArrayRead(query, PhpString(field.name)), switch field.presence {
						case QueryDefault(value): defaultValue(value);
						case QueryRequired | QueryOptional: PhpNull;
					}))
			]))
		]) {
			statements.push(statement);
		}
		final required = [
			for (field in fields)
				switch field.presence {
					case QueryRequired:
						field.name;
					case QueryOptional | QueryDefault(_):
						continue;
				}
		];
		if (required.length > 0) {
			// The keys of the required values that are null: array_keys( $values, null, true ).
			statements.push(PhpLocal("missing", PhpFunctionCall("\\array_keys", [
				PhpFunctionCall("\\array_intersect_key", [query, declaredKeys(required)]),
				PhpNull,
				PhpBool(true)
			])));
			statements.push(PhpIf(PhpBinop("!==", PhpLongArray([]), PhpVar("missing")), [
				PhpReturn(namedError("rest_missing_callback_param", "Missing parameter(s): ", "missing", true))
			]));
		}
		for (field in fields) {
			final read = PhpArrayRead(query, PhpString(field.name));
			final wrong = PhpNot(grouped(queryCheck(field.type, read)));
			statements.push(PhpIf(switch field.presence {
				case QueryOptional: PhpBinop("&&", PhpBinop("!==", PhpNull, read), wrong);
				case QueryRequired | QueryDefault(_): wrong;
			}, [
				PhpReturn(error("rest_invalid_param", "Invalid parameter(s): " + field.name, 400))
			]));
		}
		statements.push(PhpLocal(QUERY, PhpNew("\\" + privateClass(ANONYMOUS_CLASS), [query])));
		return statements;
	}

	/** The check that a query value has its field's type (`valueCheck`), and that a `String` is valid UTF-8. */
	static function queryCheck(type:PluginResponse, value:PhpExpr):PhpExpr {
		return switch type {
			case ResponseValue(HookString): PhpBinop("&&", valueCheck(type, value), PhpFunctionCall("\\wp_is_valid_utf8", [value]));
			case _: valueCheck(type, value);
		};
	}

	/** A query field's default as a PHP literal. */
	static function defaultValue(value:PluginQueryDefault):PhpExpr {
		return switch value {
			case DefaultString(text): PhpString(text);
			case DefaultInt(number): PhpInt(number);
			case DefaultBool(flag): PhpBool(flag);
		};
	}

	/** The private runtime's class of a Haxe anonymous structure, whose constructor takes the fields as an array keyed by name. */
	public static inline final ANONYMOUS_CLASS = "php._Boot.HxAnon";

	/**
		Statements that decode the JSON body of the request into `$body`, the
		record that the handler takes, or return a 400 `WP_Error`.

		The body is the request's raw body, decoded when the request has a
		JSON content type (`WP_REST_Request::is_json_content_type`), as
		WordPress decodes it, except that a JSON object stays an object
		(`json_decode( $body, false )`): with `true`, PHP would decode `{}`
		and `{"0":"a"}` to the same lists as `[]` and `["a"]`, so a record and
		an `Array` could not be told apart. WordPress has already answered
		400 `rest_invalid_json` to a JSON body that does not parse. Anything
		but a JSON object, a request without a JSON content type included,
		answers `rest_invalid_json`; an object's properties are then read as
		an array (`get_object_vars`). A field that the record does
		not declare answers `rest_invalid_param` that names it, and a missing
		field that is not optional `rest_missing_callback_param` that names
		it, as WordPress names missing route arguments. Then every field must
		have its type at every depth (`decodeInto`): a field of another type
		answers `rest_invalid_param` that names the field of the body. An
		optional field that is missing or null becomes null.

		The decoded values become the private runtime's values: a record an
		anonymous structure (`HxAnon`, built from its fields by name), an
		`Array` the runtime's `Array_hx` (`Array_hx::wrap`). Only declared
		fields are copied.
	**/
	static function decodeBody(fields:Array<PluginBodyField>, privateClass:String->String):Array<PhpStmt> {
		final body = PhpVar(BODY);
		final request = PhpVar("request");
		final statements:Array<PhpStmt> = [
			PhpLocal(BODY,
				PhpTernary(PhpMethodCall(request, "is_json_content_type", []),
					PhpFunctionCall("\\json_decode", [PhpCastString(PhpMethodCall(request, "get_body", [])), PhpBool(false)]), PhpNull)),
			PhpIf(PhpNot(PhpFunctionCall("\\is_object", [body])), [
				PhpReturn(error("rest_invalid_json", "The request body is not a JSON object.", 400))
			]),
			PhpLocal(BODY, PhpFunctionCall("\\get_object_vars", [body])),
			PhpLocal("unknown", PhpFunctionCall("\\array_keys", [
				PhpFunctionCall("\\array_diff_key", [body, declaredKeys([for (field in fields) field.name])])
			])),
			PhpIf(PhpBinop("!==", PhpLongArray([]), PhpVar("unknown")), [
				PhpReturn(namedError("rest_invalid_param", "Invalid parameter(s): ", "unknown", false))
			])
		];
		final required = [for (field in fields) if (!field.optional) field.name];
		if (required.length > 0) {
			statements.push(PhpLocal("missing", PhpFunctionCall("\\array_values", [
				PhpFunctionCall("\\array_diff", [
					PhpLongArray([for (name in required) {key: null, value: PhpString(name)}]),
					PhpFunctionCall("\\array_keys", [body])
				])
			])));
			statements.push(PhpIf(PhpBinop("!==", PhpLongArray([]), PhpVar("missing")), [
				PhpReturn(namedError("rest_missing_callback_param", "Missing parameter(s): ", "missing", false))
			]));
		}
		final temporaries = {next: 1};
		final entries:Array<PhpArrayEntry> = [];
		for (field in fields) {
			final failure = error("rest_invalid_param", "Invalid parameter(s): " + field.name, 400);
			final read = PhpArrayRead(body, PhpString(field.name));
			switch field.type {
				case ResponseValue(_) | ResponseStringEnum(_) | ResponseIntEnum(_) if (!field.optional):
					statements.push(PhpIf(PhpNot(grouped(valueCheck(field.type, read))), [PhpReturn(failure)]));
					entries.push(entry(field.name, read));
				case ResponseValue(_) | ResponseStringEnum(_) | ResponseIntEnum(_):
					final present = PhpParenthesized(PhpNullCoalesce(read, PhpNull));
					statements.push(PhpIf(PhpBinop("&&", PhpBinop("!==", PhpNull, present), PhpNot(grouped(valueCheck(field.type, read)))),
						[PhpReturn(failure)]));
					entries.push(entry(field.name, PhpNullCoalesce(read, PhpNull)));
				case ResponseRenderedContent | ResponseUrl | ResponseRecord(_) | ResponseList(_):
					final variable = "value_" + temporaries.next++;
					statements.push(PhpLocal(variable, field.optional ? PhpNullCoalesce(read, PhpNull) : read));
					final decode = decodeInto(field.type, variable, failure, privateClass, temporaries);
					if (field.optional) {
						statements.push(PhpIf(PhpBinop("!==", PhpNull, PhpVar(variable)), decode));
					} else {
						for (statement in decode) {
							statements.push(statement);
						}
					}
					entries.push(entry(field.name, PhpVar(variable)));
			}
		}
		statements.push(PhpLocal(BODY, PhpNew("\\" + privateClass(ANONYMOUS_CLASS), [PhpLongArray(entries)])));
		return statements;
	}

	/**
		Statements that check the raw JSON value in `$variable` against
		`type` and replace it with the private runtime's value, or return
		`failure`: a record must be a JSON object with exactly its fields,
		an `Array` a JSON array. `temporaries` numbers the variables of nested records
		and lists, which `decodeBody` decodes before it reads anything else.
	**/
	static function decodeInto(type:PluginResponse, variable:String, failure:PhpExpr, privateClass:String->String, temporaries:{next:Int}):Array<PhpStmt> {
		final value = PhpVar(variable);
		return switch type {
			case ResponseValue(_) | ResponseStringEnum(_) | ResponseIntEnum(_) | ResponseRenderedContent | ResponseUrl:
				[PhpIf(PhpNot(grouped(valueCheck(type, value))), [PhpReturn(failure)])];
			case ResponseRecord(fields):
				var refused = PhpBinop("!==", PhpLongArray([]), PhpFunctionCall("\\array_diff_key", [value, declaredKeys([for (field in fields) field.name])]));
				for (field in fields) {
					refused = PhpBinop("||", refused, PhpNot(PhpFunctionCall("\\array_key_exists", [PhpString(field.name), value])));
				}
				final statements:Array<PhpStmt> = [
					PhpIf(PhpNot(PhpFunctionCall("\\is_object", [value])), [PhpReturn(failure)]),
					PhpLocal(variable, PhpFunctionCall("\\get_object_vars", [value]))
				];
				final entries:Array<PhpArrayEntry> = [];
				final nested:Array<PhpStmt> = [];
				for (field in fields) {
					final read = PhpArrayRead(value, PhpString(field.name));
					switch field.type {
						case ResponseValue(_) | ResponseStringEnum(_) | ResponseIntEnum(_):
							refused = PhpBinop("||", refused, PhpNot(grouped(valueCheck(field.type, read))));
							entries.push(entry(field.name, read));
						case ResponseRenderedContent | ResponseUrl | ResponseRecord(_) | ResponseList(_):
							final inner = "value_" + temporaries.next++;
							nested.push(PhpLocal(inner, read));
							for (statement in decodeInto(field.type, inner, failure, privateClass, temporaries)) {
								nested.push(statement);
							}
							entries.push(entry(field.name, PhpVar(inner)));
					}
				}
				statements.push(PhpIf(refused, [PhpReturn(failure)]));
				for (statement in nested) {
					statements.push(statement);
				}
				statements.push(PhpLocal(variable, PhpNew("\\" + privateClass(ANONYMOUS_CLASS), [PhpLongArray(entries)])));
				statements;
			case ResponseList(item):
				final number = temporaries.next++;
				final values = "values_" + number;
				final element = "element_" + number;
				final loop = decodeInto(item, element, failure, privateClass, temporaries);
				loop.push(PhpAssign(PhpArrayAppend(PhpVar(values)), PhpVar(element)));
				[
					// A JSON array decodes to a PHP list; a JSON object stays an object.
					PhpIf(PhpNot(PhpFunctionCall("\\is_array", [value])), [PhpReturn(failure)]),
					PhpLocal(values, PhpLongArray([])),
					PhpForeach(value, element, loop),
					PhpLocal(variable, PhpStaticCall("\\" + privateClass(ARRAY_CLASS), "wrap", [PhpVar(values)]))
				];
		};
	}

	/** The check that a JSON scalar has the type of a field: a string, a 32-bit int, a bool, or one of an enum abstract's constants. */
	static function valueCheck(type:PluginResponse, value:PhpExpr):PhpExpr {
		return switch type {
			case ResponseValue(scalar): PluginHookAdapter.typeCheck(null, scalar, value);
			case ResponseStringEnum(values): oneOf(value, [for (constant in values) PhpString(constant)]);
			case ResponseIntEnum(values): oneOf(value, [for (constant in values) PhpInt(constant)]);
			case ResponseRenderedContent | ResponseUrl | ResponseRecord(_) | ResponseList(_):
				throw new wordpresshx.cli.CliFailure("WPHX5200", "a record, a list or rendered content in a JSON body has no scalar check", 6,
					"private-php-emission");
		};
	}

	/** `array( 'title' => true, ... )`: the keys of a record's fields, which `array_diff_key` takes away from a decoded object. */
	static function declaredKeys(names:Array<String>):PhpExpr {
		return PhpLongArray([for (name in names) entry(name, PhpBool(true))]);
	}

	/** A condition as one operand of `!`, in parentheses unless it is one call or already in them. */
	static function grouped(condition:PhpExpr):PhpExpr {
		return switch condition {
			case PhpParenthesized(_) | PhpFunctionCall(_, _): condition;
			case _: PhpParenthesized(condition);
		};
	}

	/**
		A 400 `WP_Error` whose message is `prefix` and the names in the list
		variable `names`, joined by `, `, as WordPress lists route arguments,
		then `suffix`;
		with `params`, the list itself too, as WordPress's own
		`rest_missing_callback_param` has it.
	**/
	static function namedError(code:String, prefix:String, names:String, params:Bool, suffix:String = ""):PhpExpr {
		final data = [entry("status", PhpInt(400))];
		if (params) {
			data.push(entry("params", PhpVar(names)));
		}
		final listed = PhpBinop(".", PhpString(prefix), PhpFunctionCall("\\implode", [PhpString(", "), PhpVar(names)]));
		return PhpNew("\\WP_Error", [
			PhpString(code),
			suffix == "" ? listed : PhpBinop(".", listed, PhpString(suffix)),
			PhpLongArray(data)
		]);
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
					case HookBool | HookVoid | HookWpPost | HookMarkup: throw new wordpresshx.cli.CliFailure("WPHX5200",
							"REST route parameters must be Int or String", 6, "private-php-emission");
				})
		];
		final query = route.handler.query;
		if (query != null) {
			for (field in query) {
				args.push(new WordPressRestArgument(field.name, queryArgumentType(field.type), switch field.presence {
					case QueryRequired: RestRequired;
					case QueryOptional: RestOptional;
					case QueryDefault(DefaultString(text)): RestDefaultString(text);
					case QueryDefault(DefaultInt(number)): RestDefaultInt(number);
					case QueryDefault(DefaultBool(flag)): RestDefaultBool(flag);
				}));
			}
		}
		return new WordPressRestRouteRegistration(route.namespace, route.path, restMethod(route.method), id(route.handler.methodName), permission, args);
	}

	/** The `args` schema type of a query value: what WordPress checks and converts the query string's text to. */
	static function queryArgumentType(type:PluginResponse):WordPressRestArgumentType {
		return switch type {
			case ResponseValue(HookString): RestString;
			case ResponseValue(HookInt): RestInt32;
			case ResponseValue(HookBool): RestBoolean;
			case ResponseStringEnum(values): RestStringEnum(values);
			case ResponseIntEnum(values): RestIntEnum(values);
			case ResponseValue(HookVoid | HookWpPost | HookMarkup) | ResponseRenderedContent | ResponseUrl | ResponseRecord(_) | ResponseList(_):
				throw new wordpresshx.cli.CliFailure("WPHX5200", "a REST query value must be a String, Int, Bool or enum abstract value", 6,
					"private-php-emission");
		};
	}

	/** The `methods` of a route's registration: a `WP_REST_Server` constant, or the name of the one method that it admits. */
	static function restMethod(method:PluginRouteMethod):WordPressRestMethod {
		return switch method {
			case RouteGet: Readable;
			case RoutePost: Creatable;
			case RoutePut: Put;
			case RoutePatch: Patch;
			case RouteDelete: Deletable;
		};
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
		arrays. `place` names the value for the report of a refused link, such as
		`the field link of block my-plugin/recipes`; a route's answer holds no link.
	**/
	public static function convert(type:PluginResponse, target:PhpExpr, read:Bool, depth:Int, chain:Null<PhpExpr>, failure:PhpExpr,
			place:String):{prepare:Array<PhpStmt>, check:Null<PhpExpr>} {
		return switch type {
			case ResponseValue(value):
				{prepare: [], check: PluginHookAdapter.typeCheck(chain, value, target)};
			case ResponseStringEnum(values):
				{prepare: [], check: and(chain, oneOf(target, [for (value in values) PhpString(value)]))};
			case ResponseIntEnum(values):
				{prepare: [], check: and(chain, oneOf(target, [for (value in values) PhpInt(value)]))};
			case ResponseRenderedContent:
				{
					prepare: [assign(target, PhpStaticCall("self", PhpTargetRules.RENDERED_METHOD, [target]))],
					check: PluginHookAdapter.typeCheck(chain, HookString, target)
				};
			case ResponseUrl:
				{
					prepare: [
						assign(target, PhpStaticCall("self", PhpTargetRules.URL_METHOD, [target, PhpString(place)]))
					],
					check: PluginHookAdapter.typeCheck(chain, HookString, target)
				};
			case ResponseRecord(fields):
				final prepare:Array<PhpStmt> = read ? [] : [assign(target, PhpCastArray(target))];
				prepare.push(assign(target, PhpLongArray([
					for (field in fields)
						entry(field.name, PhpNullCoalesce(PhpArrayRead(target, PhpString(field.name)), PhpNull))
				])));
				var check = chain;
				for (field in fields) {
					final converted = convert(field.type, PhpArrayRead(target, PhpString(field.name)), false, depth, check, failure,
						"the field "
						+ field.name
						+ " of "
						+ place);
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
				final converted = convert(item, element, false, depth + 1, null, failure, place);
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
			case ResponseValue(_) | ResponseStringEnum(_) | ResponseIntEnum(_) | ResponseRenderedContent | ResponseUrl: false;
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
