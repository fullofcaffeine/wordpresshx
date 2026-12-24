package panels;

/** A closed set: a constant is the word that WordPress stores. */
enum abstract Shelf(String) {
	final Fiction = "fiction";
	@:label("Non-fiction")
	final NonFiction = "non-fiction";
	final Unsorted = "";
}
