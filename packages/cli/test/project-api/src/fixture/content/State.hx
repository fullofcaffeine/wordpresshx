package fixture.content;

/** What a task waits for: a closed set, whose words are what WordPress stores. */
enum abstract State(String) to String {
	final Open = "open";
	@:label("In review") final InReview = "in-review";
	final Done = "";
}
