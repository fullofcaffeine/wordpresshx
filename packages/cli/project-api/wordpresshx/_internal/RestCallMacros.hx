package wordpresshx._internal;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.ExprTools;
import haxe.macro.Type;
import haxe.macro.TypeTools;
import haxe.macro.TypedExprTools;
import sys.io.File;
import wordpresshx.WordPress;
import wordpresshx._internal.PluginErrors;

/**
	The compile-time half of `Rest.call` and `Rest.use`: the route that names
	the handler, and the types of its values and its answer.

	The handler is typed here only, so none of its code is in the script. The
	routes come from the plugin plan, which the typing compile made: wphx
	writes their names into the file that `wordpress-hx-editor-routes` names.
	An editor's own compile has no plan, so it checks the types alone.
**/
@:access(wordpresshx.WordPress)
final class RestCallMacros {
	/** What the route of a call in a view script starts with; PluginEditorBuild looks for it. */
	static inline final VIEW_CALL = "wphx-view-call ";

	/** `method` is the function of `RouteCalls` that runs the request. */
	public static function request(method:String, handler:Null<Expr>, params:Null<Expr>):Expr {
		final position = Context.currentPos();
		final label = "Rest." + method;
		if (WordPress.isDisplayRequest() && (WordPress.isOmitted(handler) || !WordPress.isEditorCompile() || atCursor(handler))) {
			return WordPress.displayed([handler, params], macro null);
		}
		WordPress.refuseEmptyCall(label, [handler, params], label + "(Recipes.find, {id: 7})");
		final callback = handlerOf(handler, label);
		if (!WordPress.isEditorCompile()) {
			PluginErrors.RestCallOnServer.fail("`" + label + "` is in code that runs on the server, where `" + callback.display
				+ "` can be called without a request", callback.display,
				position);
		}
		final role = "`" + label + "` handler `" + callback.display + "`";
		// wphx refuses a view script that still has such a call, at the place that this text names.
		final route = WordPress.isViewCompile() ? VIEW_CALL + place(position) : routeOf(callback.display, role, handler.pos);
		final values:Values = {
			fields: fields(callback.arguments.slice(0, WordPress.settingsSplit(callback.arguments)), handler.pos),
			role: role,
			mayWait: method == "use"
		};
		final given = params == null || WordPress.isOmitted(params) ? {expr: EObjectDecl([]), pos: position} : params;
		final sent = valuesOf(given, values);
		final answer = TypeTools.toComplexType(callback.result);
		final call = macro @:pos(position) wordpress.hx.gutenberg.rest.RouteCalls.$method($v{route}, $sent);
		return
			method == "use" ? macro @:pos(position) ($call : wordpress.hx.gutenberg.rest.RestState<$answer>) : macro @:pos(position) ($call : wordpress.hx.gutenberg.rest.RestAnswer<$answer>);
	}

	/** `position` as Haxe writes it before an error: `src/recipes/Views.hx:7: characters 3-20`. */
	static function place(position:Position):String {
		final text = Std.string(position);
		return text.substring(text.indexOf("(") + 1, text.length - 1);
	}

	/** The method that `handler` names. Whether it may serve a route, the route's declaration checks. */
	static function handlerOf(handler:Expr, label:String):Handler {
		return switch WordPress.unwrap(Context.typeExpr(handler)).expr {
			case TField(_, FStatic(_.get() => owner, _.get() => method)) if (method.kind.match(FMethod(_))):
				switch Context.follow(method.type) {
					case TFun(arguments, result):
						{display: owner.pack.concat([owner.name, method.name]).join("."), arguments: arguments, result: result};
					case _: PluginErrors.WordPressHxDefect.fail("`" + method.name + "` has no function type", handler.pos);
				}
			case _: PluginErrors.RestCallNotHandler.fail("`" + label + "` is given `" + PluginError.quote(ExprTools.toString(handler))
					+ "`, which is not the name of a route's handler", handler.pos);
		};
	}

	/**
		The values with the types that the route takes. A record literal is
		checked where it is written, also in a condition. `null` is
		`Rest.use`'s "no values yet". Every other record is copied field by
		field: its own type may have writable or optional fields, which Haxe
		does not accept for the route's record.
	**/
	static function valuesOf(given:Expr, values:Values):Expr {
		final wanted = ComplexType.TAnonymous(values.fields);
		return switch given.expr {
			case EObjectDecl(entries) if (!WordPress.isDisplayRequest()):
				for (entry in entries) {
					refuseUnknown(entry.field, values, entry.expr.pos);
				}
				macro @:pos(given.pos) ($given : $wanted);
			case EParenthesis(inner):
				valuesOf(inner, values);
			case ETernary(condition, yes, no) | EIf(condition, yes, no) if (no != null):
				{expr: ETernary(condition, valuesOf(yes, values), valuesOf(no, values)), pos: given.pos};
			case EConst(CIdent("null")) if (values.mayWait):
				macro @:pos(given.pos) (null : Null<$wanted>);
			// Haxe reads `{}` as a block; and in a display request the values are typed as they are, so that it finds the cursor.
			case EBlock([]):
				macro @:pos(given.pos) ($given : $wanted);
			case _ if (WordPress.isDisplayRequest()):
				macro @:pos(given.pos) ($given : $wanted);
			case _:
				copied(given, values, wanted);
		};
	}

	static function copied(given:Expr, values:Values, wanted:ComplexType):Expr {
		final typed = Context.typeExpr(given);
		final names = switch Context.follow(typed.t) {
			case TAnonymous(reference): [for (field in reference.get().fields) field.name];
			case _: PluginErrors.RestCallValuesNotRecord.fail(values.role
					+ " is given `"
					+ PluginError.quote(ExprTools.toString(given))
					+ "` for its values, which is not a record",
					"{"
					+ [for (field in values.fields) field.name + ": ..."].join(", ") + "}", given.pos);
		};
		for (name in names) {
			refuseUnknown(name, values, given.pos);
		}
		final copy:Expr = {
			expr: EObjectDecl([for (name in names) {field: name, expr: macro @:pos(given.pos) given.$name}]),
			pos: given.pos
		};
		final sent = macro @:pos(given.pos) ($copy : $wanted);
		final source = Context.storeTypedExpr(typed);
		return values.mayWait && WordPress.isNullOf(typed.t, _ -> true) ? macro @:pos(given.pos) {
			final given = $source;
			given == null ? null : $sent;
		} : macro @:pos(given.pos) {
			final given = $source;
			$sent;
			};
	}

	static function atCursor(expression:Expr):Bool {
		return switch expression.expr {
			case EDisplay(_, _): true;
			case EField(inner, _) | EParenthesis(inner): atCursor(inner);
			case _: false;
		};
	}

	/** Haxe reports a name that the route does not take without a position, because a macro's object has none for its names. */
	static function refuseUnknown(name:String, values:Values, position:Position):Void {
		final names = [for (field in values.fields) field.name];
		if (names.indexOf(name) >= 0) {
			return;
		}
		final message = values.role + " takes no `" + name + "`";
		if (names.length == 0) {
			PluginErrors.RestCallNoValues.fail(message + ": its route takes no values", name, position);
		}
		PluginErrors.RestCallUnknownValue.fail(message, name, PluginError.nameChoice(name, names), position);
	}

	/** The name of the one route that `handler` serves, such as `GET /recipes/{id}`. */
	static function routeOf(handler:String, role:String, position:Position):String {
		final path = Context.definedValue("wordpress-hx-editor-routes");
		if (path == null || WordPress.isDisplayRequest()) {
			return "";
		}
		final names = [
			for (line in File.getContent(path).split("\n"))
				if (StringTools.startsWith(line, handler + "\t")) line.substr(handler.length + 1)
		];
		return switch names {
			case [name]: name;
			case []: PluginErrors.RestCallNoRoute.fail(role + " serves no route of the plugin", handler, position);
			case _: PluginErrors.RestCallManyRoutes.fail(role + " serves `" + names.join("` and `") + "`, so the call does not say which one it means",
					handler, position);
		};
	}

	/**
		One record of all values: path values, and the fields of `query` and
		`body`. No name is in two of them (WPHX7226, WPHX7232, WPHX7233).
		`position` must not hold the values: at a cursor inside the position
		of `:optional`, Haxe completes the names of metadata.
	**/
	static function fields(arguments:Array<{name:String, opt:Bool, t:Type}>, position:Position):Array<Field> {
		final result:Array<Field> = [];
		final add = (name:String, type:Type, optional:Bool) -> result.push({
			name: name,
			access: [AFinal],
			kind: FVar(TypeTools.toComplexType(type)),
			meta: optional ? [{name: ":optional", pos: position}] : [],
			pos: position
		});
		for (argument in arguments) {
			switch Context.follow(argument.t) {
				case TAnonymous(record):
					final members = record.get().fields.copy();
					WordPress.sortFields(members);
					for (member in members) {
						add(member.name, member.type, member.meta.has(":optional") || member.meta.has(":default"));
					}
				case _:
					add(argument.name, argument.t, false);
			}
		}
		return result;
	}

	/**
		Refuse, in the typed code of the class `owner`, a call whose answer
		is thrown away: one that gives a `RestAnswer` and stands as a
		statement, or as the result of a function that returns `Void`.
	**/
	public static function refuseUnused(owner:ClassType):Void {
		final members = owner.statics.get().concat(owner.fields.get());
		final constructor = owner.constructor;
		if (constructor != null) {
			members.push(constructor.get());
		}
		for (member in members) {
			final body = member.expr();
			if (body != null) {
				check(body, true, true);
			}
		}
	}

	/** `used`: whether something takes the value of `expression`. `returns`: whether the function around it returns a value. */
	static function check(expression:TypedExpr, used:Bool, returns:Bool):Void {
		switch expression.expr {
			case TFunction(body):
				check(body.expr, false, !body.t.match(TAbstract(_.get() => {name: "Void", pack: []}, _)));
			case TReturn(value) if (value != null):
				check(value, returns, returns);
			case TBlock(statements):
				for (index => statement in statements) {
					check(statement, used && index == statements.length - 1, returns);
				}
			case TIf(condition, yes, no):
				check(condition, true, returns);
				check(yes, used, returns);
				if (no != null) {
					check(no, used, returns);
				}
			case TSwitch(subject, cases, otherwise):
				check(subject, true, returns);
				for (branch in cases) {
					check(branch.expr, used, returns);
				}
				if (otherwise != null) {
					check(otherwise, used, returns);
				}
			case TTry(body, catches):
				check(body, used, returns);
				for (branch in catches) {
					check(branch.expr, used, returns);
				}
			case TWhile(condition, body, _) | TFor(_, condition, body):
				check(condition, true, returns);
				check(body, false, returns);
			case TParenthesis(inner) | TMeta(_, inner) | TCast(inner, null):
				check(inner, used, returns);
			case _:
				if (!used && expression.expr.match(TCall(_, _)) && isAnswer(expression.t)) {
					PluginErrors.RestCallUnused.report("The answer of a `Rest.call` is not used here, so a failure would pass unseen", expression.pos);
				}
				TypedExprTools.iter(expression, inner -> check(inner, true, returns));
		}
	}

	static function isAnswer(type:Type):Bool {
		return switch Context.follow(type) {
			case TInst(_.get() => owner, _): owner.name == "RestAnswer" && owner.pack.join(".") == "wordpress.hx.gutenberg.rest";
			case _: false;
		};
	}
}

private typedef Handler = {
	/** Its class and name, as the plugin plan writes a route's handler. */
	final display:String;

	final arguments:Array<{name:String, opt:Bool, t:Type}>;
	final result:Type;
}

/** The values that a route takes: a record's fields, how messages name the call, and whether null may stand for them. */
private typedef Values = {
	final fields:Array<Field>;
	final role:String;
	final mayWait:Bool;
}
#end
