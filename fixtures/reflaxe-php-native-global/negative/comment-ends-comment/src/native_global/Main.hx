package native_global;

class Main {
	public static function main():Void {
		// A literal with */ would end the PHP block comment early.
		Sys.println(NativeFormat.commented("translators: a */ b", NativeFormat.format("%1$s works", "typed-native-php")));
	}
}
