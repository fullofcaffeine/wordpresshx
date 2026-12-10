package negative;

import fixture.editor.NoteViews;
import negative.blocks.Card;
import wordpresshx.WordPress;

/** An earlier saved form belongs in the deprecations of the static block whose form it was. */
final class BlocksDeprecatedOutside {
	public static final definition = WordPress.plugin();

	static final earlier = Blocks.deprecated(Card, {version: "1.0.0", save: NoteViews.save});
}
