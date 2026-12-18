package wordpress.hx.output._internal;

/**
	PHP's `preg_replace`, as the run-time check of a URL that only WordPress
	knows calls it.

	`Url.checked` writes this call around a `String` that markup will write
	as a URL, with the rule of `Url.literal` as the pattern, and gives the
	result the type `ValidatedUrl`. Application code has no reason to call
	it: it returns a `String`, which a URL position of server HXX refuses.
	reflaxe.php emits the call as the root-qualified PHP function.
**/
extern class UrlCheck {
	@:phpGlobalFunction("preg_replace")
	public static function replace(pattern:String, replacement:String, subject:String):String;
}
