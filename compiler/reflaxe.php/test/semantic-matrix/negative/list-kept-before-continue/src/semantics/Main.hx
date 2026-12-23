package semantics;

class Main {
	public static function main():Void {
		Sys.println(kept());
	}

	static function kept():String {
		final names = ["a"];
		var last = ["k"];
		var pass = 0;
		do {
			pass++;
			if (pass == 2) {
				last = names;
				continue;
			}
			names.push("b");
		} while (pass < 4);
		return last.join(",");
	}
}
