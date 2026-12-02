package semantics;

/**
	An application abstract with a `@:from` function stays rejected. The
	function (like the constructor) is a static of the implementation class, so
	the abstract is not plain; that class is application-owned, and its first
	member already falls outside the admitted subset.
**/
abstract Percent(Int) {
	inline function new(value:Int) {
		this = value;
	}

	@:from static function fromInt(value:Int):Percent {
		return new Percent(value > 100 ? 100 : value);
	}
}

class Main {
	static function clamp(seed:Int):Percent {
		return seed;
	}

	public static function main():Void {
		Sys.println("conversion-abstract-over-int:stock-pass");
	}
}
