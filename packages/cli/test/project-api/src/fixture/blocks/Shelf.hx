package fixture.blocks;

/** The attributes of the shelf block, whose loader reads posts. */
@:structInit final class Shelf {
	public final size = 3;
	public final genre = Genre.Fiction;
}

/** A closed set, whose constants are the words that WordPress stores. */
enum abstract Genre(String) {
	final Fiction = "fiction";
	@:label("Non-fiction")
	final NonFiction = "non-fiction";
}
