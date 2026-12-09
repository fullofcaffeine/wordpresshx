package native_global;

class Main {
	public static function main():Void {
		final note = "translators: built at run time";
		Sys.println(NativeFormat.commented(note, NativeFormat.format("%1$s works", "typed-native-php")));
	}
}
