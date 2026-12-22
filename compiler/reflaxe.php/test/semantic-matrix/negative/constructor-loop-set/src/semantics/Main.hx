package semantics;

class Main {
	public static function main():Void {
		new Label("").show("b");
	}
}

class Label {
	final text:String;

	public function new(text:String) {
		for (index in 0...text.length) {
			this.text = text;
		}
	}

	public function show(before:String):Void {
		Sys.println(before + text);
	}
}
