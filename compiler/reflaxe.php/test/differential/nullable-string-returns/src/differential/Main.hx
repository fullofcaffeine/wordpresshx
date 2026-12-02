package differential;

/**
	Returns that mix String and Null<String>.

	A function declared Null<String> may return null, a Null<String> value, or
	a String value; PHP declares it `?string`. A function declared String may
	return only String values, so reflaxe.php rejects a Null<String> value
	there (see the negative fixtures nullable-string-return-from-string-*).
	A closure declared String inside a Null<String> function must not change
	what the function itself may return.
**/
class Main {
	public static function main():Void {
		final missing:Null<String> = null;
		final present:Null<String> = "present";
		if (Text.isMissing(Text.passThrough(missing))) {
			Sys.println("passThrough(null) returns null");
		} else {
			Sys.println("passThrough(null) returns a String");
		}
		if (Text.isMissing(Text.passThrough(present))) {
			Sys.println("passThrough(\"present\") returns null");
		} else {
			Sys.println("passThrough(\"present\") returns a String");
		}
		if (Text.isMissing(Text.literal(missing))) {
			Sys.println("literal returns null");
		} else {
			Sys.println("literal returns a String");
		}
		if (Text.isMissing(Text.stringLocal(missing))) {
			Sys.println("stringLocal returns null");
		} else {
			Sys.println("stringLocal returns a String");
		}
		if (Text.isMissing(Text.nullLiteral(present))) {
			Sys.println("nullLiteral returns null");
		} else {
			Sys.println("nullLiteral returns a String");
		}
		if (Text.isMissing(Text.afterClosure(missing))) {
			Sys.println("afterClosure(null) returns null");
		} else {
			Sys.println("afterClosure(null) returns a String");
		}
		Sys.println(Text.greet("Ada"));
	}
}

class Text {
	public static function isMissing(value:Null<String>):Bool {
		return value == null;
	}

	public static function passThrough(value:Null<String>):Null<String> {
		return value;
	}

	public static function literal(value:Null<String>):Null<String> {
		return "literal";
	}

	public static function stringLocal(value:Null<String>):Null<String> {
		final text:String = "local";
		return text;
	}

	public static function nullLiteral(value:Null<String>):Null<String> {
		return null;
	}

	public static function afterClosure(value:Null<String>):Null<String> {
		final suffix = "!";
		final shout = function(text:String):String {
			return text + suffix;
		};
		final shouted = shout("unused");
		return value;
	}

	public static function greet(name:String):String {
		return "Hello, " + name;
	}
}
