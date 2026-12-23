package wordpresshx._internal;

import haxe.macro.Expr;
#if macro
import haxe.io.Path;
import haxe.macro.Compiler;
import haxe.macro.Context;
import haxe.macro.Type;
#end

/**
	Gives each project function that ends in a complete `switch` without a
	default one more `return` at its end, in the private PHP compile.

	Haxe knows that `switch result { case Updated(_): return ...; case
	Refused | Failed: return ...; }` covers every constructor. Its PHP returns
	from each branch of a chain of `if` and `else if` without a last `else`,
	so PHPStan reports that the function can end without a value, and `wphx
	build` would refuse ordinary Haxe. The compile that checks the plugin has
	already refused a `switch` that leaves a case out and a function that does
	not return a value on each way.

	A value outside the enum, which only PHP code or an extern can give,
	matches no case. PHP then gives null from the end of the function, and so
	does the `return` added here.

	`return switch ...` as the last statement of a function with a declared
	result type gets a local variable instead, which an `inline` function may
	have: Haxe inlines no function that returns before its end.
**/
final class ReturnSwitchMacros {
	/**
		What the added `return` gives: null, or nothing in a function whose
		result Haxe has inferred as `Void`, which can return no null.
	**/
	public static macro function afterLastCase():Expr {
		// Haxe reads `{}` as an empty object here, and this as no value.
		return isNoValue(Context.getExpectedType()) ? macro if (false) {} : macro null;
	}

	#if macro
	/** Whether a function has the result type `Void`, or none so far. `Null<T>` is a value, also with an unknown `T`. */
	static function isNoValue(type:Null<Type>):Bool {
		return switch type {
			case null: true;
			case TMono(known): isNoValue(known.get());
			case TType(_, _): isNoValue(Context.follow(type, true));
			case TAbstract(_.get() => {pack: [], name: "Void"}, []): true;
			case _: false;
		}
	}

	/** The init macro of the private PHP compile. */
	public static function nameResults():Void {
		Compiler.addGlobalMetadata("", "@:build(wordpresshx._internal.ReturnSwitchMacros.build())", true, true, false);
	}

	/** The build macro of `nameResults`; it changes only classes in the project's source roots. */
	public static function build():Null<Array<Field>> {
		final owner = Context.getLocalClass();
		if (owner == null || !inProject(Context.getPosInfos(owner.get().pos).file)) {
			return null;
		}
		var changed = false;
		final fields = Context.getBuildFields();
		for (field in fields) {
			switch field.kind {
				case FFun(definition):
					final type = definition.ret;
					final body = definition.expr;
					if (body != null && (type == null || !isVoid(type, field.pos))) {
						final named = type == null ? null : returnLocal(body, type);
						final rewritten = named == null && (field.access ?? []).indexOf(AInline) < 0 ? returnAfter(body) : named;
						if (rewritten != null) {
							definition.expr = rewritten;
							changed = true;
						}
					}
				case _:
			}
		}
		return changed ? fields : null;
	}

	static function inProject(file:String):Bool {
		final roots = Context.definedValue("wordpress-hx-source-roots");
		final path = Path.normalize(file);
		return Lambda.exists(roots == null || roots == "" ? [] : roots.split(","),
			root -> StringTools.startsWith(path, Path.addTrailingSlash(Path.normalize(root))));
	}

	/** `body` with its last `return` of a `switch` without a default through a local variable, or null when it has none. */
	static function returnLocal(body:Expr, type:ComplexType):Null<Expr> {
		return switch body.expr {
			case EBlock(statements) if (statements.length > 0):
				final last = returnLocal(statements[statements.length - 1], type);
				last == null ? null : {expr: EBlock(statements.slice(0, statements.length - 1).concat([last])), pos: body.pos};
			case EReturn(value) if (value != null && openSwitch(value)):
				macro @:pos(body.pos) {
					final wphxReturned:$type = $value;
					return wphxReturned;
				};
			case _: null;
		}
	}

	/**
		`body` with a `return` after its last statement, or null when that does
		not end in a `switch` without a default. Haxe would leave a `return`
		out that it knows to be never reached, so the statement goes into an
		`if` on a local variable, which is always true.
	**/
	static function returnAfter(body:Expr):Null<Expr> {
		if (!returnsFromOpenSwitch(body) || !returns(body)) {
			return null;
		}
		return switch body.expr {
			case EBlock(statements) if (statements.length > 0):
				final last = returnAfter(statements[statements.length - 1]);
				last == null ? null : {expr: EBlock(statements.slice(0, statements.length - 1).concat([last])), pos: body.pos};
			case _:
				macro @:pos(body.pos) {
					final wphxHasCase = true;
					if (wphxHasCase)
						$body;
					@:nullSafety(Off) return wordpresshx._internal.ReturnSwitchMacros.afterLastCase();
				};
		}
	}

	/** Whether every way through a statement ends in a `return` with a value or a `throw`, when a `switch` covers each case. */
	static function returns(statement:Null<Expr>):Bool {
		return statement != null && switch statement.expr {
			case EReturn(value): value != null;
			case EThrow(_): true;
			case EBlock(statements): statements.length > 0 && returns(statements[statements.length - 1]);
			case EIf(_, then, otherwise): returns(then) && returns(otherwise);
			case ESwitch(_, cases, fallback): (fallback == null || returns(fallback)) && !Lambda.exists(cases, item -> !returns(item.expr));
			case ETry(body, catches): returns(body) && !Lambda.exists(catches, item -> !returns(item.expr));
			case EParenthesis(inner) | EMeta(_, inner): returns(inner);
			case _: false;
		}}

	/** Whether one of the ways through a statement ends in a `switch` without a default. */
	static function returnsFromOpenSwitch(statement:Null<Expr>):Bool {
		return statement != null && switch statement.expr {
			case EReturn(value): value != null && openSwitch(value);
			case EBlock(statements): statements.length > 0 && returnsFromOpenSwitch(statements[statements.length - 1]);
			case EIf(_, then, otherwise): returnsFromOpenSwitch(then) || returnsFromOpenSwitch(otherwise);
			case ESwitch(_, cases, fallback): (fallback == null && !Lambda.exists(cases,
					isDefault)) || returnsFromOpenSwitch(fallback) || Lambda.exists(cases, item -> returnsFromOpenSwitch(item.expr));
			case ETry(body, catches): returnsFromOpenSwitch(body) || Lambda.exists(catches, item -> returnsFromOpenSwitch(item.expr));
			case EParenthesis(inner) | EMeta(_, inner): returnsFromOpenSwitch(inner);
			case _: false;
		}}

	static function openSwitch(value:Expr):Bool {
		return switch value.expr {
			case ESwitch(_, cases, fallback): (fallback == null && !Lambda.exists(cases,
					isDefault)) || Lambda.exists(cases, item -> item.expr != null && openSwitch(item.expr));
			case EBlock(statements) if (statements.length > 0): openSwitch(statements[statements.length - 1]);
			case EIf(_, then, otherwise): openSwitch(then) || (otherwise != null && openSwitch(otherwise));
			case EParenthesis(inner) | EMeta(_, inner) | ECheckType(inner, _): openSwitch(inner);
			case _: false;
		}
	}

	/** Whether a declared result is `Void`, also through a `typedef`: no variable can hold it. */
	static function isVoid(type:ComplexType, position:Position):Bool {
		return switch type {
			case TPath({name: "Void"}): true;
			// A type parameter of the function does not resolve here, and is no `Void`.
			case _: try Context.follow(Context.resolveType(type, position))
					.match(TAbstract(_.get() => {pack: [], name: "Void"}, [])) catch (error:haxe.macro.Expr.Error) false;
		}
	}

	static function isDefault(item:Case):Bool {
		return item.guard == null && Lambda.exists(item.values, value -> value.expr.match(EConst(CIdent("_"))));
	}
	#end
}
