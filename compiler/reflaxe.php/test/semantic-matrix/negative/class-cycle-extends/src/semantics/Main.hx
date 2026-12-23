package semantics;

class Main {
	public static function text():String {
		return "base";
	}

	public static function main():Void {
		Sys.println(Child.label());
	}
}

class Child extends Main {
	public static function label():String {
		return Main.text();
	}
}
