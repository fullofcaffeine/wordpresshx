package wordpress.hx.hxx._internal;

import wordpress.hx.hxx.FormAction;
#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Type;
import wordpress.hx.output._internal.OutputBrand;
#end

/**
	The producer of `FormAction`, for the macro of the project API that
	declares admin actions (`AdminPage.action`), which writes a call of `of`
	as it writes one of `CheckedUrl.of`.
**/
class FormTarget {
	/** The action `name`, a string literal, whose form class is `form`, written as its class name. **/
	public static macro function of(name:ExprOf<String>, form:Expr):Expr {
		final formType = switch Context.typeExpr(form).expr {
			case TTypeExpr(TClassDecl(reference)): TInst(reference, []);
			case _: Context.error("internal error: a form action needs a form class", form.pos);
		};
		final contract = switch Context.getType("wordpress.hx.hxx.FormAction") {
			case TAbstract(reference, _): TAbstract(reference, [formType]);
			case _: Context.error("internal error: FormAction is not an abstract", form.pos);
		};
		return OutputBrand.relabel(Context.typeExpr(name), contract, name.pos);
	}
}
