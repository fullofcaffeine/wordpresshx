package semantics;

class Main {
	public static function main():Void {
		Sys.println(new Label("a", 2).show());
	}
}

class Label {
	final text:String;

	public function new(text:String, size:Int) {
		this.text = text + size;
	}

	public function show():String {
		return text;
	}
}
