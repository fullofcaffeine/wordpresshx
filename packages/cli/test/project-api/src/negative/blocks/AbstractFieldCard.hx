package negative.blocks;

abstract Headline(String) {}

/** An abstract over String is a type of its own, which stored attributes cannot be checked against. */
@:structInit final class AbstractFieldCard {
	public final headline:Headline;
}
