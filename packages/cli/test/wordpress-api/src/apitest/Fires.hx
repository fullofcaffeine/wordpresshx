package apitest;

import wordpresshx.WordPress;

/**
	Fires the plugin's own hooks, once per case, in a fixed order.
	harness.php stands in for the callbacks of other plugins and chooses what
	a filter returns by the value it gets; test-wordpress-api.py holds the
	lines, the WordPress calls and the PHP of `price`, `limited`, `visible`
	and `announce`, written by hand.
**/
final class Fires {
	/** Used before its declaration is typed, as in any class that declares its own hooks. */
	static function price(label:String, count:Int):String {
		return caption.apply(label, count * 2, true);
	}

	static function limited(count:Int):Int {
		return limit.apply(count);
	}

	static function visible(shown:Bool):Bool {
		return visibility.apply(shown);
	}

	static function announce(id:Int):Void {
		saved.fire(id, "O'Neil \\ $id");
		ready.fire();
	}

	public static final caption:FilterHook<(label:String, count:Int, featured:Bool) -> String> = Hook.declareFilter("api_test_caption");
	public static final limit:FilterHook<(count:Int) -> Int> = Hook.declareFilter("api_test_limit");
	public static final visibility:FilterHook<(shown:Bool) -> Bool> = Hook.declareFilter("api_test_visibility");
	public static final saved:ActionHook<(id:Int, name:String) -> Void> = Hook.declareAction("api_test_saved");
	public static final ready:ActionHook<() -> Void> = Hook.declareAction("api_test_ready");

	static final steps:Array<String> = [];

	/** Without WordPress, on the Haxe interpreter: nothing listens. */
	static function main():Void {
		announce(7);
		Sys.println(price("html", 3) + " " + limited(4) + " " + visible(true));
	}

	public static function run():Void {
		for (label in ["unheard", "html", "null", "int", "array", "object"]) {
			Sys.println("caption " + label + ": " + price(label, 3));
		}
		for (count in 1...13) {
			Sys.println("limit " + count + ": " + limited(count));
		}
		Sys.println("visible: " + visible(true) + " " + visible(false));
		announce(7);
		// Each argument once, the value first; a filter inside the value of another.
		final nested = caption.apply(caption.apply(step("html"), 1, false), Std.parseInt(step("4")) ?? 0, step("x") == "x");
		Sys.println("nested: " + nested + " after " + steps.join(" "));
		// A filter inside another argument than the value, whose own value must survive it.
		Sys.println("nested later: " + caption.apply("html", limit.apply(2), visibility.apply(true)));
		// An exception of a callback, and one of the report itself, which must not silence the next report.
		for (label in ["throws", "report throws", "null"]) {
			try {
				Sys.println("caption " + label + ": " + price(label, 0));
			} catch (error:haxe.Exception) {
				Sys.println("caption " + label + " threw: " + error.message);
			}
		}
	}

	static function step(value:String):String {
		steps.push(value);
		return value;
	}

	/** What a listener of `_doing_it_wrong` calls (harness.php): the filter goes wrong again inside its own report. */
	@:keep public static function inside():String {
		return price("null", 1);
	}
}
