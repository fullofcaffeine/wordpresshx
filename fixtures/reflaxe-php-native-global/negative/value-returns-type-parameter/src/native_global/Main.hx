package native_global;

class Main {
	public static function main():Void {
		final found:String = NativeAny.make("value-returns-type-parameter");
		Sys.println(found);
	}
}
