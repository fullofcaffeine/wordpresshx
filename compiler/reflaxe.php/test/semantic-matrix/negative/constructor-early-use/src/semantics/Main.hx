package semantics;

/** In Haxe the field is null here, and reading it stops PHP. **/
class Main {
	public static function main():Void {
		new Label("a").show("b");
	}
}

class Label {
	final text:String;

	public function new(text:String) {
		show("early ");
		this.text = text;
	}

	public function show(before:String):Void {
		Sys.println(before + text);
	}
}
