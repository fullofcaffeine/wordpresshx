package wordpress.hx.output._internal;

/**
	PHP's `preg_replace` and `strval`, as the run-time check of a URL that
	only WordPress knows calls them.

	`CheckedUrl.of` writes these calls around a `String` that markup will
	write as a URL, and gives the result the type `ValidatedUrl`. Application
	code has no reason to call them: they return a `String`, which a URL
	position of server HXX refuses. reflaxe.php emits each call as the
	root-qualified PHP function.
**/
extern class UrlCheck {
	@:phpGlobalFunction("preg_replace")
	public static function replace(pattern:String, replacement:String, subject:String):String;

	/**
		The value as a string. Haxe sees a `String`, but a value from
		WordPress, such as a filter's result, can be anything at run time.
	**/
	@:phpGlobalFunction("strval")
	public static function text(value:String):String;
}
