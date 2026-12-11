package negative;

import negative.blocks.Card;
import wordpresshx.WordPress;

/** Options written as `null` are written: they are not an object literal. */
final class BlocksOptionsNull {
	public static final definition = WordPress.plugin({
		blocks: [Blocks.dynamicBlock(Card, null)]
	});
}
