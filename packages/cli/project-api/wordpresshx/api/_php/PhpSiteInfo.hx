package wordpresshx.api._php;

#if php
import wordpresshx.api._php.Native;

/** `SiteInfo` on PHP: `get_option`, with a value that is not a string read as `""`. */
final class PhpSiteInfo {
	public static function text(option:String):String {
		final value = Native.get_option(option, "");
		return Native.is_string(value) ? Native.strval(value) : "";
	}
}
#end
