package semantics;

class Main {
	public static function main():Void {
		Sys.println("" + size(new Label("a"), 2));
	}

	static function size(/* label:String */ label:Label, extra:Int):Int {
		return label.show().length + extra;
	}
}

class Label {
	final text:String;

	public function new(text:String) {
		this.text = text;
	}

	public function show():String {
		return text;
	}
}
