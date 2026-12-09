package semantics;

enum abstract Status(String) {
	final Draft = "draft";

	public inline function toString():String {
		return this;
	}
}

class Main {
	public static function main():Void {
		Sys.println(Render.badge(Draft));
	}
}

class Render {
	public static function badge(status:Status):String {
		return status.toString();
	}
}
