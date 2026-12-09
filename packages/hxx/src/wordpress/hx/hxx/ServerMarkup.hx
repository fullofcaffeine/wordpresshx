package wordpress.hx.hxx;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import wordpress.hx.output._internal.OutputBrand;
#end

/**
	HTML produced by server HXX: static markup plus contextually escaped values.

	A function declared to return `ServerMarkup` may return inline markup
	directly when the build enables `wordpress.hx.hxx.ServerHxx`:

	```haxe
	public static function card(title:String, url:ValidatedUrl):ServerMarkup {
		return <article><h2>{title}</h2><a href={url}>Open</a></article>;
	}
	```

	Only the server HXX lowerer creates values of this type, after it has
	escaped every interpolated value for its position (ADR-012 compiler
	markup). It has no constructor and no conversion from or to `String`, so
	a string that happens to contain markup cannot become `ServerMarkup`, and
	markup cannot be passed where a `String` is required. (Haxe's `+` still
	accepts it next to a string; server HXX then escapes the result as text.)
	At run time it is the PHP string the lowerer built.

	In a program reflaxe.php compiles, application code has no other way to
	make one: reflaxe.php rejects every member Haxe marks `:has_untyped`,
	does not lower unchecked type conversions, and rejects a native extern
	call used as a value unless the extern is declared to return `String`.
	Untrusted compiler macros, and libraries that replace SDK modules on the
	class path, are outside this guarantee (ADR-012). A PHP caller is not
	bound by Haxe types, so a `ServerMarkup` parameter called from foreign
	PHP is trusted input.
**/
abstract ServerMarkup(String) {
	/**
		Markup that renders nothing: the empty string, as `ServerMarkup`. A
		function that returns `ServerMarkup` returns it where it has nothing
		to show, such as a dynamic block's render function in a state that
		renders no element at all (a render.php that prints nothing). Like
		the markup that server HXX writes, it is made at compile time; it
		adds no way to turn a `String` into markup.
	**/
	public static macro function empty():ExprOf<ServerMarkup> {
		final position = Context.currentPos();
		return OutputBrand.relabel({expr: TConst(TString("")), pos: position, t: Context.getType("String")}, Context.getType("wordpress.hx.hxx.ServerMarkup"),
			position);
	}
}
