package wordpresshx._internal;

import haxe.macro.Expr;
#if macro
import haxe.io.Path;
import haxe.macro.Compiler;
import haxe.macro.Context;
import haxe.macro.Type;
#end

/**
	Gives each project function that has a declared result type and ends in a
	complete `switch` without a default one more `return` at its end, in the
	private PHP compile.

	Haxe knows that `switch result { case Updated(_): return ...; case
	Refused | Failed: return ...; }` covers every constructor. Its PHP returns
	from each branch of a chain of `if` and `else if` without a last `else`,
	so PHPStan reports that the function can end without a value, and `wphx
	build` would refuse ordinary Haxe. A `switch` that leaves a value out stays
	an error of Haxe.

	A value outside the enum, which only PHP code or an extern can give,
	matches no case. PHP then gives null from the end of the function, and so
	does the `return` added here.

	`return switch ...` as the last statement gets a local variable instead,
	which an `inline` function may have: Haxe inlines no function that returns
	before its end.

	A function without a declared result type stays as it is. Its result can
	be `Void`, where Haxe accepts a `switch` that leaves a value out, and
	nothing here can know that before Haxe types the function.
**/
final class ReturnSwitchMacros {
	#if macro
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
					if (body != null && type != null) {
						final named = returnLocal(body, type);
						final rewritten = named == null && (field.access ?? []).indexOf(AInline) < 0 ? returnAfter(body) : named;
						// The type last: to resolve one can run an author's macro a second time.
						if (rewritten != null && !isVoid(type, field.pos)) {
							definition.expr = rewritten;
							changed = true;
						}
					}
				case _:
			}
		}
		return changed ? fields : null;
	}

	/** Whether `file` is in a source root of the project. */
	public static function inProject(file:String):Bool {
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
		`if` on a local variable, which is always true. That also hides from
		Haxe a way without a `return`, such as a number that no case has, in
		code under `#if php`, which only this compile reads. So the statement is
		the value of a variable: there Haxe refuses a `switch` that leaves a
		value out, at the author's line.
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
				// A name that the author's code does not have, so that it hides none of theirs.
				var name = "wphxHasCase";
				final written = new haxe.macro.Printer().printExpr(body);
				while (written.indexOf(name) >= 0) {
					name += "_";
				}
				macro @:pos(body.pos) {
					final $name = true;
					if ($i{name}) {
						final wphxReturned = $body;
					}
					@:nullSafety(Off) return null;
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
