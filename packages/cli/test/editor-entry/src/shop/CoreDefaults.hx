package shop;

import wordpress.hx.gutenberg.block.CoreBlock;

/** WordPress blocks held in static fields: a constant, whose block the compile knows, and a variable, whose it does not. */
final class CoreDefaults {
	public static final LIST:CoreBlock = List;
	public static var current:CoreBlock = Paragraph;
	public static final ALL:Array<CoreBlock> = [Paragraph];
}
