package corner.shop;

/** An offer of the week: a product of the shop, and how many percent cheaper it is. */
@:structInit final class Offer {
	@:label("Product") public final product = "";
	@:label("Percent off") public final percent = 10;
}
