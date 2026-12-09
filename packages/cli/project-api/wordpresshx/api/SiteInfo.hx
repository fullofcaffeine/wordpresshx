package wordpresshx.api;

/**
	The site's name and tagline from Settings > General.

	Each value is the stored text, or `""` when WordPress holds something
	other than text there; a plugin's own text setting follows the same
	rule. Like `Posts`, plugin code that stock Haxe compiles can call these
	functions, and the markup package gets their values from a loader.
**/
final class SiteInfo {
	/** The site title (WordPress option `blogname`). */
	public static function name():String {
		#if php
		return wordpresshx.api._php.PhpSiteInfo.text("blogname");
		#else
		throw new haxe.exceptions.NotImplementedException("wordpresshx.api has only a PHP backend");
		#end
	}

	/** The tagline (WordPress option `blogdescription`). */
	public static function description():String {
		#if php
		return wordpresshx.api._php.PhpSiteInfo.text("blogdescription");
		#else
		throw new haxe.exceptions.NotImplementedException("wordpresshx.api has only a PHP backend");
		#end
	}
}
