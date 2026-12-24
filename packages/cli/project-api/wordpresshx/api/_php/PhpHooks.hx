package wordpresshx.api._php;

#if php
import wordpresshx.api._php.Native;

/**
	The result of the plugin's own filter on PHP. `apply` calls WordPress's
	`apply_filters` where it is written, and one of these functions with what
	it returned.

	The callbacks are code of other plugins, so the result can be anything.
	The rules are those of the generated adapters, which check what a hook
	passes to the plugin's own callbacks: a value of the declared type, or the
	canonical decimal text of an `Int`, is taken, and for any other the value
	before the filter stays, with a report.
**/
final class PhpHooks {
	static inline final INT_MAX = 2147483647;

	/*
		True while `_doing_it_wrong` runs. It fires hooks of its own, and a
		listener can lead back to this filter: the second mismatch then
		gives its value without a report, which would never end.
	 */
	static var reporting = false;

	public static function text(hook:String, value:String, result:NativeValue):String {
		if (Native.is_string(result)) {
			return Native.strval(result);
		}
		report(hook, result, "a string");
		return value;
	}

	public static function integer(hook:String, value:Int, result:NativeValue):Int {
		if (Native.is_int(result) || (Native.is_string(result) && Std.string(Native.intval(result)) == Native.strval(result))) {
			final given = Native.intval(result);
			if (given >= -INT_MAX - 1 && given <= INT_MAX) {
				return given;
			}
		}
		report(hook, result, "an int from -2147483648 to 2147483647");
		return value;
	}

	public static function flag(hook:String, value:Bool, result:NativeValue):Bool {
		if (Native.is_bool(result)) {
			return Native.boolValue(result);
		}
		report(hook, result, "a bool");
		return value;
	}

	static function report(hook:String, result:NativeValue, expected:String):Void {
		if (reporting) {
			return;
		}
		reporting = true;
		try {
			Native._doing_it_wrong("apply_filters",
				"A callback of the filter "
				+ hook
				+ " returned a value of the type "
				+ Native.gettype(result)
				+ ", not "
				+ expected
				+ ". The value before the filter is used.",
				"");
		} catch (error:php.Throwable) {
			reporting = false;
			throw error;
		}
		reporting = false;
	}
}
#end
