package semantics;

class Main {
	public static function main():Void {
		Sys.println("" + shared());
	}

	static function shared():Int {
		final names = [1];
		final same = given(names);
		same.push(2);
		return names.length;
	}

	static function given(numbers:Array<Int>):Array<Int> {
		return numbers;
	}
}
