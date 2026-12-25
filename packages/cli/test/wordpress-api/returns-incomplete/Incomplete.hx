package;

/** Only the private PHP compile reads this code, so it must report a number that no case has, and a way without a `return`. **/
final class Incomplete {
	static inline final FIRST = 1;

	#if php
	#if written
	static function label(number:Int):String {
		switch number {
			case 1:
				return "one";
			case 2:
				return "two";
		}
	}
	#elseif value
	static function label(number:Int):String {
		return number < 0 ? "negative" : switch number {
			case FIRST: "first";
		}
	}
	#elseif missing
	static function label(number:Int):String {
		if (number > 0) {
			return number == 1 ? "one" : switch number == 2 {
				case true: "two";
				case false: "more";
			}
		}
	}
	#else
	static function label(number:Int):String {
		switch number {
			case FIRST:
				return "first";
		}
	}
	#end
	#end
	static function main():Void {
		Sys.println(label(3));
	}
}
