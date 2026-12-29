package wordpress.hx.hxx;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import wordpress.hx.output._internal.OutputBrand;
#end

/**
	Ready-made `ServerMarkup` values.

	These factories live in their own class so `ServerMarkup` needs no
	static methods and a typing build can use them without loading the
	HXX parser through `ServerHxx`.
**/
class Markup {
	/**
		Markup that renders nothing: the empty string, as `ServerMarkup`. A
		function that returns `ServerMarkup` returns it where it has nothing
		to show, such as a dynamic block's render function in a state that
		renders no element at all (a render.php that prints nothing). Like the
		markup that server HXX writes, it is made at compile time; it adds no
		way to turn a `String` into markup.
	**/
	public static macro function empty():ExprOf<ServerMarkup> {
		final position = Context.currentPos();
		return OutputBrand.relabel({expr: TConst(TString("")), pos: position, t: Context.getType("String")}, Context.getType("wordpress.hx.hxx.ServerMarkup"),
			position);
	}
}
