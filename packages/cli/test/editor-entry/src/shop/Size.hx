package shop;

/** How much an errand carries: a closed set of post meta. */
enum abstract Size(String) {
	final SmallBag = "small";
	@:label("By car") final Car = "car";
}
