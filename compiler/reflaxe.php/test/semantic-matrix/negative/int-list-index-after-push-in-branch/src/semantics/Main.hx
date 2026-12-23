package semantics;

class Main {
	public static function main():Void {
		Sys.println("" + second(false));
	}

	static function second(more:Bool):Int {
		final sizes = [1];
		if (more) {
			sizes.push(3);
		}
		return sizes[1];
	}
}
