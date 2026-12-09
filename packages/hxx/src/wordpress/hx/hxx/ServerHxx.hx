package wordpress.hx.hxx;

#if macro
import haxe.macro.Compiler;
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.ExprTools;
import wordpress.hx.hxx._internal.ServerHxxLowerer;
import wordpress.hx.output._internal.OutputBrand;
#end

/**
	Server HXX: inline markup returned directly from typed Haxe functions.

	Add `--macro wordpress.hx.hxx.ServerHxx.enable()` to a server (PHP) build.
	Inside a function declared to return `ServerMarkup`, inline markup then
	becomes `ServerMarkup`: static HTML concatenated with WordPress escaping
	calls for each interpolated value, checked against the HXX element and
	attribute table at compile time. The declared return type is the HXX
	context (ADR-011); markup anywhere else is left alone.

	Markup that no macro processes is a Haxe compile error ("Markup literals
	must be processed by a macro"), so it is never emitted raw.
**/
class ServerHxx {
	/**
		Private so that the declared return type stays the only HXX context:
		the build macro inserts the call, with `@:privateAccess`, only inside
		functions declared to return ServerMarkup.
	**/
	static macro function lower(markup:Expr):Expr {
		return ServerHxxLowerer.lower(markup);
	}

	/**
		Markup that renders nothing: the empty string, as `ServerMarkup`. A
		function that returns `ServerMarkup` returns it where it has nothing
		to show, such as a dynamic block's render function in a state that
		renders no element at all (a render.php that prints nothing). Like the
		markup that server HXX writes, it is made at compile time; it adds no
		way to turn a `String` into markup. (It lives here, not on
		`ServerMarkup`, because reflaxe.php reads `ServerMarkup` as a plain
		string only while that abstract declares no members.)
	**/
	public static macro function empty():ExprOf<ServerMarkup> {
		final position = Context.currentPos();
		return OutputBrand.relabel({expr: TConst(TString("")), pos: position, t: Context.getType("String")}, Context.getType("wordpress.hx.hxx.ServerMarkup"),
			position);
	}

	/**
		The body of the `<for>` block numbered `id`, lowered where Haxe types
		the comprehension that `lower` wrote for it. Private for the same
		reason as `lower`.
	**/
	static macro function lowerLoopBody(id:Int):Expr {
		return ServerHxxLowerer.lowerLoopBody(id);
	}

	#if macro
	public static function enable():Void {
		Compiler.addGlobalMetadata("", "@:build(wordpress.hx.hxx.ServerHxx.build())", true, true, false);
	}

	public static function build():Array<Field> {
		final fields = Context.getBuildFields();
		for (field in fields) {
			switch field.kind {
				case FFun(fn):
					rewriteFunction(fn);
				default:
			}
		}
		return fields;
	}

	/** Lowers the markup in a function declared to return ServerMarkup, and looks for such functions nested in others. **/
	static function rewriteFunction(fn:Function):Void {
		if (fn.expr == null) {
			return;
		}
		fn.expr = returnsServerMarkup(fn) ? lowerMarkup(fn.expr) : findMarkupFunctions(fn.expr);
	}

	static function findMarkupFunctions(expression:Expr):Expr {
		return switch expression.expr {
			case EFunction(kind, fn):
				rewriteFunction(fn);
				{expr: EFunction(kind, fn), pos: expression.pos};
			default:
				ExprTools.map(expression, findMarkupFunctions);
		};
	}

	static function lowerMarkup(expression:Expr):Expr {
		return switch expression.expr {
			case EMeta(metadata, _) if (metadata.name == ":markup"):
				final call = macro @:privateAccess wordpress.hx.hxx.ServerHxx.lower($expression);
				call.pos = expression.pos;
				call;
			case EFunction(kind, fn) if (!returnsServerMarkup(fn)):
				// A nested function with another declared type is not an HXX context.
				if (fn.expr != null) {
					fn.expr = findMarkupFunctions(fn.expr);
				}
				{expr: EFunction(kind, fn), pos: expression.pos};
			default:
				ExprTools.map(expression, lowerMarkup);
		};
	}

	/**
		True when the function's declared return type names ServerMarkup, as
		`ServerMarkup` (imported) or `wordpress.hx.hxx.ServerMarkup`. A
		different type with the same name fails at the return, because the
		lowered markup has type wordpress.hx.hxx.ServerMarkup.
	**/
	static function returnsServerMarkup(fn:Function):Bool {
		return switch fn.ret {
			case TPath({
				name: "ServerMarkup",
				pack: [],
				sub: null,
				params: null | []
			}): true;
			case TPath({
				name: "ServerMarkup",
				pack: ["wordpress", "hx", "hxx"],
				sub: null,
				params: null | []
			}): true;
			default: false;
		};
	}
	#end
}
