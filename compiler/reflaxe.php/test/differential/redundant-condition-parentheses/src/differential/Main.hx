package differential;

/**
	Conditions written with redundant parentheses.

	Haxe keeps the inner parentheses as a typed node. reflaxe.php used to check
	"is this a Bool?" before removing that node, so an Int or String comparison
	in extra parentheses was rejected. A warm compile server produces the same
	node for ordinary conditions of unchanged modules.
**/
class Main {
	static function isAnswer(value:Int):Bool {
		if ((value == 42)) {
			return true;
		} else {
			return false;
		}
	}

	static function isGreeting(text:String):Bool {
		if (((text == "hello"))) {
			return true;
		} else {
			return false;
		}
	}

	public static function main():Void {
		if (isAnswer(42)) {
			Sys.println("((42 == 42)) is true");
		} else {
			Sys.println("((42 == 42)) is false");
		}
		if (isAnswer(7)) {
			Sys.println("((7 == 42)) is true");
		} else {
			Sys.println("((7 == 42)) is false");
		}
		if (isGreeting("hello")) {
			Sys.println("(((\"hello\" == \"hello\"))) is true");
		} else {
			Sys.println("(((\"hello\" == \"hello\"))) is false");
		}
	}
}
