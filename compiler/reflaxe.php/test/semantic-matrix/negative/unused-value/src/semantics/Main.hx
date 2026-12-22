package semantics;

class Main {
	static function shown(count:Int, name:String):Bool {
		Sys.println(name + count);
		return true;
	}

	public static function main():Void {
		final count = Std.string(3).length;
		count > 0 && shown(count, "count ");
	}
}
