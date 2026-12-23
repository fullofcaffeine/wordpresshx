package semantics;

class Main {
	public static function main():Void {
		Sys.println(text());
	}

	static function text():String {
		return StringTools.hex(255);
	}
}
