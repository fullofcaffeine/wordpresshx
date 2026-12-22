package semantics;

class Main {
	public static function main():Void {
		new Label("").show("b");
	}
}

class Label {
	final text:String;

	public function new(text:String) {
		this.text = this.text + text;
	}

	public function show(before:String):Void {
		Sys.println(before + text);
	}
}
