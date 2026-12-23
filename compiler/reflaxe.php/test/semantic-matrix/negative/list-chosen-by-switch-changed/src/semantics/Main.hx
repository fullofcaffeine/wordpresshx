package semantics;

class Main {
	public static function main():Void {
		Sys.println("" + kept(1));
	}

	static function kept(choice:Int):Int {
		final names = ["a"];
		final chosen = switch (choice) {
			case 1: names;
			case 2: ["m"];
			case _: ["n"];
		};
		chosen.push("b");
		return names.length;
	}
}
