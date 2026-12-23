package semantics;

typedef Card = {
	final title:String;
}

typedef Dish = {
	final title:String;
	final minutes:Int;
}

class Main {
	public static function main():Void {
		Sys.println(title({title: "Soup", minutes: 5}).title);
	}

	static function title(dish:Dish):Card {
		return dish;
	}
}
