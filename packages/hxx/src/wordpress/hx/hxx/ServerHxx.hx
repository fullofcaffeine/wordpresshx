package wordpress.hx.hxx;

#if macro
import haxe.macro.Compiler;
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.ExprTools;
import wordpress.hx.hxx._internal.ServerHxxLowerer;
#end

/**
	Server HXX: inline markup returned directly from typed Haxe functions.

	Add `--macro wordpress.hx.hxx.ServerHxx.enable()` to a server (PHP) build.
	Every inline markup expression then becomes `ServerMarkup`: static HTML
	concatenated with WordPress escaping calls for each interpolated value,
	checked against the HXX element and attribute table at compile time.

	Without `enable()`, Haxe rejects inline markup at compile time ("Markup
	literals must be processed by a macro"), so it is never emitted raw.
**/
class ServerHxx {
	public static macro function lower(markup:Expr):Expr {
		return ServerHxxLowerer.lower(markup);
	}

	#if macro
	public static function enable():Void {
		Compiler.addGlobalMetadata("", "@:build(wordpress.hx.hxx.ServerHxx.build())", true, true, false);
	}

	public static function build():Array<Field> {
		final fields = Context.getBuildFields();
		for (field in fields) {
			rewriteField(field);
		}
		return fields;
	}

	static function rewriteField(field:Field):Void {
		switch field.kind {
			case FFun(fn) if (fn.expr != null):
				fn.expr = rewriteExpression(fn.expr);
			case FVar(type, value) if (value != null):
				field.kind = FVar(type, rewriteExpression(value));
			case FProp(getter, setter, type, value) if (value != null):
				field.kind = FProp(getter, setter, type, rewriteExpression(value));
			default:
		}
	}

	static function rewriteExpression(expression:Expr):Expr {
		return switch expression.expr {
			case EMeta(metadata, _) if (metadata.name == ":markup"):
				final call = macro wordpress.hx.hxx.ServerHxx.lower($expression);
				call.pos = expression.pos;
				call;
			default:
				ExprTools.map(expression, rewriteExpression);
		};
	}
	#end
}
