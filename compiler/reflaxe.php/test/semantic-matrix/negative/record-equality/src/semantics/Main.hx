package semantics;

typedef Card = {
	final title:String;
}

class Main {
	public static function main():Void {
		Sys.println(same({title: "a"}, {title: "a"}) ? "same" : "other");
	}

	static function same(left:Card, right:Card):Bool {
		return left == right;
	}
}
