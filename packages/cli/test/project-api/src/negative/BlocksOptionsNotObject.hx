package negative;

import negative.blocks.Note;
import wordpresshx.WordPress;

/** The options are read at compile time, so they are written in place. */
final class BlocksOptionsNotObject {
	static final options = {title: "Note"};
	public static final definition = WordPress.plugin({
		blocks: [Blocks.staticBlock(Note, options)]
	});
}
