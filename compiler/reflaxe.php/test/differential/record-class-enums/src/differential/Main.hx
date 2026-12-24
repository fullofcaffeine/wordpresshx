package differential;

/** A closed enum abstract over String: each value is one of its constants. **/
enum abstract Shelf(String) to String {
	final Fiction = "fiction";
	final NonFiction = "non-fiction";
	final Unsorted = "";
}

/** A closed enum abstract over Int, with a negative constant. **/
enum abstract Level(Int) {
	final Low = -1;
	final High = 2;
}

/** A record class whose defaults are constants of closed enum abstracts. **/
@:structInit final class Book {
	public final title = "Untitled";
	public final shelf = Shelf.NonFiction;
	public final level = Level.Low;
	public final returned:Shelf;
}

/**
	Reads, compares, switches over and copies the enum fields of a record
	class, in literals that give them and in ones that take their defaults.
**/
class Main {
	public static function main():Void {
		Sys.println(Books.line({returned: Fiction}));
		Sys.println(Books.line({
			title: "Maps",
			shelf: Unsorted,
			level: High,
			returned: Shelf.NonFiction
		}));
		Sys.println(Books.line({shelf: null, returned: Unsorted}));
		Sys.println(Books.all([{returned: Fiction}, {title: "Tea", shelf: Fiction, returned: Fiction}]));
	}
}

class Books {
	public static function line(book:Book):String {
		return book.title + " in " + room(book) + ", " + (book.shelf : String) + (book.level == High ? ", high" : ", low")
			+ (book.shelf == book.returned ? ", at home" : ", away") + (book.returned != Shelf.Unsorted ? ", sorted" : "");
	}

	/** Every constant, and no other case. **/
	public static function room(book:Book):String {
		return switch book.shelf {
			case Fiction: "the hall";
			case NonFiction: "the reading room";
			case Unsorted: "a box";
		};
	}

	public static function all(books:Array<Book>):String {
		var text = "";
		for (book in books) {
			text += "[" + line({
				title: book.title + "!",
				shelf: book.shelf,
				level: book.level,
				returned: Unsorted
			}) + "]";
		}
		return text;
	}
}
