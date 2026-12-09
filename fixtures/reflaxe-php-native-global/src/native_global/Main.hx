package native_global;

class Main {
	public static function main():Void {
		NativePrintf.write("%s\n", "typed-native-php");
		// The comment prints just before the call, on the same line.
		Sys.println(NativeFormat.commented("translators: %1$s: a tool name", NativeFormat.format("%1$s works", "typed-native-php")));
	}
}
