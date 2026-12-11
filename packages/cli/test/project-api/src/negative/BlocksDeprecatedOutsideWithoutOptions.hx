package negative;

import negative.blocks.Card;
import wordpresshx.WordPress;

/** Outside the deprecations of a static block, a call without options is refused for where it is. */
final class BlocksDeprecatedOutsideWithoutOptions {
	public static final definition = WordPress.plugin();

	static final earlier = Blocks.deprecated(Card);
}
