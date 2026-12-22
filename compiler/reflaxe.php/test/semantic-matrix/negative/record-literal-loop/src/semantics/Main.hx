package semantics;

typedef Dish = {
	final title:String;
}

class Main {
	public static function main():Void {
		Sys.println(label("Soup"));
	}

	static function label(title:String):String {
		var text = "";
		for (dish in ([{title: title}, {title: "Tea"}] : Array<Dish>)) {
			text += dish.title;
		}
		return text;
	}
}
