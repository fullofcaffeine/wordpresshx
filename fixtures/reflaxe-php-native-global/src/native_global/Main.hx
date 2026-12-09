package native_global;

class Main {
	public static function main():Void {
		NativePrintf.write("%s\n", "typed-native-php");
		// The comment prints on its own line, and the value on the next.
		Sys.println(NativeFormat.commented("translators: %1$s: a tool name", NativeFormat.format("%1$s works", "typed-native-php")));
		// As an argument, the call it is in puts one argument on each line, so the next call is two lines after the comment.
		Sys.println(NativeFormat.format(NativeFormat.commented("translators: %1$s: a tool name", "%1$s prints"),
			NativeFormat.format("%1$s", "typed-native-php")));
	}
}
