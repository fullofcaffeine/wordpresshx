package semantics;

class Main {
	public static function main():Void {
		final missing:Null<String> = null;
		final present = false;
		Sys.println(present ? "present" : missing);
	}
}
