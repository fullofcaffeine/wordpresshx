package native_global;

class Main {
	public static function main():Void {
		final found:String = NativeLookup.find("value-returns-nullable");
		Sys.println(found);
	}
}
