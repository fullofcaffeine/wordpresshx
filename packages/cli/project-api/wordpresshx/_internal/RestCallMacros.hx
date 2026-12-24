package wordpresshx._internal;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.ExprTools;
import haxe.macro.Type;
import haxe.macro.TypeTools;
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
	/** `method` is the function of `RouteCalls` that runs the request. */
	public static function request(method:String, handler:Null<Expr>, params:Null<Expr>):Expr {
		final position = Context.currentPos();
		final label = "Rest." + method;
		if (WordPress.isDisplayRequest() && (WordPress.isOmitted(handler) || !WordPress.isEditorCompile() || atCursor(handler))) {
			return WordPress.displayed([handler, params], macro null);
		}
		WordPress.refuseEmptyCall(label, [handler, params], label + "(Recipes.find, {id: 7})");
		final callback = WordPress.staticMethod(handler, "`" + label + "` handler");
		if (!WordPress.isEditorCompile()) {
			PluginErrors.RestCallOnServer.fail("`" + label + "` is in code that runs on the server, where `" + callback.display
				+ "` can be called without a request", callback.display,
				position);
		}
		final route = routeOf(callback.className + "." + callback.methodName, "`" + label + "` handler `" + callback.display + "`", callback.display,
			handler.pos);
		final given = params == null || WordPress.isOmitted(params) ? {expr: EObjectDecl([]), pos: position} : params;
		final taken = fields(callback.arguments.slice(0, WordPress.settingsSplit(callback.arguments)), handler.pos);
		refuseUnknown(given, [for (field in taken) field.name], "`" + label + "` handler `" + callback.display + "`");
		final values = ComplexType.TAnonymous(taken);
		final answer = TypeTools.toComplexType(callback.result);
		final call = macro @:pos(position) wordpress.hx.gutenberg.rest.RouteCalls.$method($v{route}, @:pos(given.pos) ($given : $values));
		return
			method == "use" ? macro @:pos(position) ($call : wordpress.hx.gutenberg.rest.RestState<$answer>) : macro @:pos(position) ($call : wordpress.hx.gutenberg.rest.RestAnswer<$answer>);
	}

	/** Haxe reports a name that the route does not take without a position, because a macro's object has none for its names. */
	static function refuseUnknown(given:Expr, names:Array<String>, role:String):Void {
		switch given.expr {
			case EObjectDecl(entries) if (!WordPress.isDisplayRequest()):
				for (entry in entries) {
					if (names.indexOf(entry.field) < 0) {
						final message = role + " takes no `" + entry.field + "`";
						if (names.length == 0) {
							PluginErrors.RestCallNoValues.fail(message + ": its route takes no values", entry.field, entry.expr.pos);
						}
						PluginErrors.RestCallUnknownValue.fail(message, entry.field, PluginError.nameChoice(entry.field, names), entry.expr.pos);
					}
				}
			case _:
		}
	}

	static function atCursor(expression:Expr):Bool {
		return switch expression.expr {
			case EDisplay(_, _): true;
			case EField(inner, _) | EParenthesis(inner): atCursor(inner);
			case _: false;
		};
	}

	/** The name of the one route that `handler` serves, such as `GET /recipes/{id}`. */
	static function routeOf(handler:String, role:String, display:String, position:Position):String {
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
			case []: PluginErrors.RestCallNoRoute.fail(role + " serves no route of the plugin", display, position);
			case _: PluginErrors.RestCallManyRoutes.fail(role + " serves `" + names.join("` and `") + "`, so the call does not say which one it means",
					display, position);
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
}
#end
