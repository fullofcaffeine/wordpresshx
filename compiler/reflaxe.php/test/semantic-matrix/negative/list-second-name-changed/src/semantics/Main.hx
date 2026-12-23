package semantics;

class Main {
	public static function main():Void {
		Sys.println("" + shared());
	}

	static function shared():Int {
		final names = ["a"];
		final same = names;
		same.push("b");
		return names.length;
	}
}
