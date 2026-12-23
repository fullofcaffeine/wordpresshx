package semantics;

class Main {
	public static function main():Void {
		Sys.println("" + kept(1));
	}

	static function kept(choice:Int):Int {
		final names = ["a"];
		var last = ["k"];
		switch (choice) {
			case 1:
				last = names;
			case 2:
				last = ["m"];
			case _:
				last = ["n"];
		}
		names.push("b");
		return last.length;
	}
}
