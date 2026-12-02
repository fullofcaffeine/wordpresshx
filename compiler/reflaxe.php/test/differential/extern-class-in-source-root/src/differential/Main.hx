package differential;

/** Calls an inline method of an extern class that lives in the source root. **/
class Main {
	public static function main():Void {
		final doubled:Int = Native.twice(3);
		if (doubled == 6) {
			Sys.println("Native.twice(3) == 6");
		} else {
			Sys.println("Native.twice(3) != 6");
		}
	}
}
