package semantics;

class Main {
	public static function main():Void {
		Sys.println(text({kind: Small}));
	}

	static function text(size:{final kind:Kind;}):String {
		return size.kind == Small ? "small" : "large";
	}
}

enum abstract Kind(String) {
	final Small = "s";
	final Large = "l";

	static function __init__():Void {
		Sys.println("first");
	}
}
