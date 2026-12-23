package semantics;

class Main {
	public static function main():Void {
		Sys.println(text(null));
	}

	static function text(label:Null<String>):String {
		label ??= "none";
		return "" + label;
	}
}
