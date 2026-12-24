package;

/** Only the private PHP compile reads this code, so it must report a number that no case has. **/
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
