package differential;

import differential.Checked.Checks;
import haxe.extern.EitherType;

/** Converts to String by itself, so it goes where a String is asked for. **/
abstract Title(String) from String to String {}

/** Converts to String, and also to a type that says nothing about its value. **/
abstract Slug(String) from String to EitherType<String, Int> to String {}

@:structInit final class Options {
	public final size:Int;
	public final title:String = "Untitled";
	public final limit:Int = 3;
	public final open:Bool = true;
}

@:structInit final class Entry {
	public final text:Checked;
	public final title:Title;
}

/**
	Values that keep the type Haxe gives them. Haxe passes each argument for
	an optional field as a `Null<T>`, an unchecked conversion; and it puts
	the body of an inline method where the method is called.
**/
class Main {
	public static function main():Void {
		Sys.println(Pages.options("Soup", 4, false));
		Sys.println(Pages.entries("Stew", true));
		Sys.println(Pages.entries("Rice", false));
		Sys.println(Pages.slugs("rice-soup"));
	}
}

class Pages {
	public static function options(title:Title, count:Int, ready:Bool):String {
		final given:Options = {
			size: count,
			title: title,
			limit: count,
			open: ready
		};
		final computed:Options = {
			size: 1,
			title: ready ? "ready" : name("x"),
			limit: count + 1,
			open: !ready
		};
		final left:Options = {size: 2, title: null};
		return line(given) + line(computed) + line(left);
	}

	public static function entries(title:String, ready:Bool):String {
		final entry:Entry = {text: home(), title: title};
		final list:Array<Entry> = [entry, {text: ready ? home() : chosen(ready), title: "Last"}];
		return bracketed(home())
			+ bracketed(chosen(ready))
			+ [for (item in list) item.title + show(item.text)].join(", ") + show(chosen(ready)) + showAll([home(), chosen(false)]);
	}

	public static function slugs(text:String):String {
		final slug:Slug = text;
		final plain:String = slug;
		return name(slug) + " " + plain + " " + inlined(slug) + " " + joined([slug, "last"]);
	}

	static function joined(texts:Array<String>):String {
		return texts.join(",");
	}

	static inline function inlined(text:String):String {
		return name(text);
	}

	static inline function home():Checked {
		return Checks.of("/home");
	}

	static inline function chosen(ready:Bool):Checked {
		return ready ? Checks.of("/ready") : Checks.of("/waiting");
	}

	static inline function bracketed(text:Checked):String {
		return "[" + Checks.text(text) + "]";
	}

	static function show(text:Checked, mark:Title = "!"):String {
		return text == home() ? " home" + mark : " other" + mark;
	}

	static function showAll(texts:Array<Checked>):String {
		var line = "";
		for (text in texts) {
			line += show(text, "?");
		}
		return line;
	}

	static function name(suffix:String):String {
		return "name-" + suffix;
	}

	static function line(options:Options):String {
		return options.title + ":" + options.size + ":" + options.limit + (options.open ? ":open;" : ":shut;");
	}
}
