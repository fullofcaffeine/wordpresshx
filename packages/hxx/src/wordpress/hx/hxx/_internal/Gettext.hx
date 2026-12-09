package wordpress.hx.hxx._internal;

/**
	WordPress's gettext functions and PHP's `sprintf`, as the markup package
	calls them.

	`wordpresshx.I18n.tr` and `trn` write these calls in code that reflaxe.php
	compiles; application code has no reason to. reflaxe.php emits each call
	as the root-qualified PHP function named here, with the literal text and
	text domain that the macro wrote, so `wp i18n make-pot` finds the strings
	in the generated PHP. A value goes through `sprintf` as text: PHP's
	`%1$d` reads a decimal string as the integer.
**/
extern class Gettext {
	@:phpGlobalFunction("__")
	public static function text(text:String, domain:String):String;

	@:phpGlobalFunction("_x")
	public static function context(text:String, context:String, domain:String):String;

	@:phpGlobalFunction("_n")
	public static function plural(single:String, plural:String, count:Int, domain:String):String;

	@:phpGlobalFunction("_nx")
	public static function pluralContext(single:String, plural:String, count:Int, context:String, domain:String):String;

	/**
		The gettext call `value` after its `translators:` comment, which
		WordPress's coding standards and `wp i18n make-pot` read just before
		the call. reflaxe.php prints the comment on its own line and the call
		on the next, so `make-pot` gives the comment to no other call.
	**/
	@:phpComment
	public static function translators(comment:String, value:String):String;

	@:phpGlobalFunction("sprintf")
	public static function format1(format:String, a:String):String;

	@:phpGlobalFunction("sprintf")
	public static function format2(format:String, a:String, b:String):String;

	@:phpGlobalFunction("sprintf")
	public static function format3(format:String, a:String, b:String, c:String):String;

	@:phpGlobalFunction("sprintf")
	public static function format4(format:String, a:String, b:String, c:String, d:String):String;
}
