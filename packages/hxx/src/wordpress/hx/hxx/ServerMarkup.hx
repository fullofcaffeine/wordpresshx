package wordpress.hx.hxx;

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
	refuses a value whose real type is not the one that its place asks for,
	also behind an unchecked conversion, and rejects a native extern
	call used as a value unless the extern is declared to return `String`.
	Untrusted compiler macros, and libraries that replace SDK modules on the
	class path, are outside this guarantee (ADR-012). A PHP caller is not
	bound by Haxe types, so a `ServerMarkup` parameter called from foreign
	PHP is trusted input.
**/
abstract ServerMarkup(String) {}
