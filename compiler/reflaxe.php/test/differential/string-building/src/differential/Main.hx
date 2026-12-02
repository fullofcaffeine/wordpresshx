package differential;

/**
	Builds text the way a server template does: a conditional expression
	chooses between two pieces of text, Std.string writes an Int, and an
	array comprehension joined into one String writes a piece for each
	element of a list. Static String methods take String, Int, Bool, and
	Array<String> parameters.

	Trace.mark prints when it runs, so the output also shows that a
	conditional evaluates only the branch it selects, and that a
	comprehension evaluates its text once for each element, in order.
**/
class Main {
	public static function main():Void {
		Sys.println(Render.status("Write tests", true));
		Sys.println(Render.status("Ship", false));
		Sys.println(Render.kind(""));
		Sys.println(Render.kind("note"));
		Sys.println(Render.size(0));
		Sys.println(Render.size(1));
		Sys.println(Render.size(7));
		Sys.println(Render.count("zero", 0));
		Sys.println(Render.count("negative", -42));
		Sys.println(Render.count("largest", 2147483647));
		Sys.println(Render.next(2147483647));
		Sys.println(Render.list(["a", "b & c", "<d>", "é🚀"], ", "));
		Sys.println("[" + Render.list([], "-") + "]");
		Sys.println(Render.items(["one", "two"]));
		Sys.println(Render.items([]));
		Sys.println(Render.wrapped(["x", "y"], "(", ")"));
		Sys.println(Render.flagged(["p", "q"], true));
		Sys.println(Render.flagged(["p", "q"], false));
		Sys.println(Render.twice(["m", "n"]));
		Sys.println(Render.choose(true, false));
		Sys.println(Render.choose(false, true));
		Sys.println(Render.choose(false, false));
		Sys.println(Render.traced(["first", "second"], true));
		Sys.println(Render.traced(["first", "second"], false));
		Sys.println(Render.grid(["a", "b"], ["1", "2"]));
		Sys.println(Render.numbered(["x", "y"], 3, "#"));
	}
}

class Render {
	public static function status(title:String, done:Bool):String {
		return "<li>" + title + (done ? " (done)" : " (open)") + "</li>";
	}

	public static function kind(name:String):String {
		return name == "" ? "unnamed" : "kind " + name;
	}

	public static function size(count:Int):String {
		return count == 0 ? "none" : count == 1 ? "one" : count > 5 ? "many" : "some";
	}

	public static function count(label:String, value:Int):String {
		return label + ": " + Std.string(value);
	}

	/** The Int addition wraps to the smallest Int before Std.string writes it. **/
	public static function next(value:Int):String {
		return "next: " + Std.string(value + 1);
	}

	public static function list(values:Array<String>, separator:String):String {
		return values.join(separator);
	}

	public static function items(values:Array<String>):String {
		return "<ul>" + [for (value in values) "<li>" + value + "</li>"].join("") + "</ul>";
	}

	/** The text reads two String parameters of the enclosing function; Haxe keeps its parentheses. **/
	public static function wrapped(values:Array<String>, open:String, close:String):String {
		return [for (value in values) (open + value + close)].join(" ");
	}

	/** The text reads a Bool parameter in a conditional. **/
	public static function flagged(values:Array<String>, marked:Bool):String {
		return [for (value in values) marked ? "*" + value : value].join(",");
	}

	/** One comprehension reads another, which Haxe first copies into a local. **/
	public static function twice(values:Array<String>):String {
		return [for (doubled in [for (value in values) value + value]) "[" + doubled + "]"].join("");
	}

	/** A comprehension inside the text of another reads the outer variable. **/
	public static function grid(rows:Array<String>, columns:Array<String>):String {
		return [for (row in rows) [for (column in columns) row + column].join(",")].join(";");
	}

	/** The text reads an Int and a String parameter. **/
	public static function numbered(values:Array<String>, start:Int, mark:String):String {
		return [for (value in values) mark + Std.string(start) + " " + value].join(", ");
	}

	public static function choose(first:Bool, second:Bool):String {
		return first ? Trace.mark("first") : second ? Trace.mark("second") : Trace.mark("neither");
	}

	public static function traced(values:Array<String>, upper:Bool):String {
		return [
			for (value in values)
				upper ? Trace.mark("upper " + value) : Trace.mark("lower " + value)
		].join("|");
	}
}

class Trace {
	public static function mark(label:String):String {
		Sys.println("mark " + label);
		return label;
	}
}
