package wordpresshx._internal;

#if macro
import haxe.io.Path;
import haxe.macro.Compiler;
import haxe.macro.Context;
import haxe.macro.Expr;

/**
	Gives the value of each project function that ends in `return switch ...`
	a local variable first, in the private PHP compile, when the `switch` has
	no default.

	Haxe knows that `return switch result { case Updated(_): ...; case
	Refused | Failed: ...; }` covers every constructor. Its PHP returns from
	each branch of a chain of `if` and `else if` without a last `else`, so
	PHPStan reports that the function can end without a value, and `wphx
	build` would refuse ordinary Haxe. With the variable, each branch sets it
	and one `return` follows them all. Both forms do the same: the compile
	that checks the plugin has already refused a `switch` that leaves a case
	out.

	A function needs a declared result type, which gives the variable its
	type.
**/
final class ReturnSwitchMacros {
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
					if (type != null && body != null) {
						final rewritten = returnLocal(body, type);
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
}
#end
