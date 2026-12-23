package semantics;

import haxe.ds.ArraySort;

class Main {
	public static function main():Void {
		Sys.println(text(["b", "a"]));
	}

	static function text(names:Array<String>):String {
		final sorted = names;
		ArraySort.sort(sorted, (a, b) -> a.length - b.length);
		return names.join("");
	}
}
