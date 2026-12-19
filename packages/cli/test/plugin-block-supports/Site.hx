package typed.supports;

import typed.supports.editor.*;
import wordpresshx.WordPress;

/**
	Typed block supports, all static blocks:

	- the row lays out the blocks it holds in a flex row that does not wrap,
	  centred, and an author may not turn it into a column;
	- the gallery lays out its blocks in a grid of columns at least 16rem
	  wide, in an element inside it;
	- the box's padding may be set at the top and bottom only, and its margin
	  only on the vertical axis;
	- the badge has two styles, plain, the default, and framed.
**/
final class Site {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Row, {
				title: "Flex row",
				category: Design,
				supports: {
					layout: {
						type: Flex,
						flexWrap: NoWrap,
						justifyContent: Center,
						allowOrientation: false
					}
				},
				edit: RowViews.edit,
				save: RowViews.save
			}),
			Blocks.staticBlock(Gallery, {
				title: "Grid gallery",
				category: Design,
				supports: {layout: {type: Grid, minimumColumnWidth: "16rem"}},
				edit: GalleryViews.edit,
				save: GalleryViews.save
			}),
			Blocks.staticBlock(Box, {
				title: "Spaced box",
				category: Design,
				supports: {spacing: {padding: [Top, Bottom], margin: [Vertical]}},
				edit: BoxViews.edit,
				save: BoxViews.save
			}),
			Blocks.staticBlock(Badge, {
				title: "Styled badge",
				category: Design,
				styles: [
					{name: "plain", label: "Plain", isDefault: true},
					{name: "framed", label: "Framed"}
				],
				edit: BadgeViews.edit,
				save: BadgeViews.save
			})
		]
	});
}
