package semantics;

class Main {
	public static function main():Void {
		final valueCount = [1.5].length;
		if (valueCount == 1) {
			Sys.println("unsupported-array-length:stock-pass");
		} else {
			Sys.println("unsupported-array-length:stock-fail");
		}
	}
}
