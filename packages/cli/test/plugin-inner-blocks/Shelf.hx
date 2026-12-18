package nested.cards;

/**
	The shelf's heading. The shelf is a dynamic block, so the editor and the
	server's render function both take this class, which lives beside Site,
	outside the editor and markup packages.
**/
@:structInit final class Shelf {
	public final heading = "Reading";
}
