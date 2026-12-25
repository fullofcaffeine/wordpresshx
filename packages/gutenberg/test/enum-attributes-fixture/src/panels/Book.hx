package panels;

/** A block with an attribute of a closed set and a list of its constants. */
@:structInit final class Book {
	public final shelf = Shelf.NonFiction;
	public final alsoOn:Array<Shelf> = [Shelf.Fiction];
}
