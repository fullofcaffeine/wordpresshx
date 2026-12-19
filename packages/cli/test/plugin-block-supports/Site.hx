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
	- the badge has two styles, plain, the default, and framed;
	- the panel has three variations, each with its tone: a note panel, the
	  default, that starts with a paragraph; a warning panel for the inserter
	  and the toolbar's switcher, with two columns, a heading and a
	  paragraph; and a quiet panel only for the switcher;
	- block transforms: a panel becomes a frame of its tone that keeps the
	  panel's blocks (a `to` transform of the panel); one or more labels merge
	  into one label list (a `from` transform of the list); and a list becomes
	  a label of its first label (a `from` transform of the label).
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
			}),
			Blocks.staticBlock(Panel, {
				title: "Varied panel",
				category: Design,
				allowedBlocks: [Paragraph, Heading],
				transforms: {
					to: [{block: Frame, transform: LabelTransforms.frameOf}]
				},
				variations: [
					{
						name: "note",
						title: "Note panel",
						description: "A panel that starts with a paragraph.",
						icon: "info",
						attributes: {tone: "note"},
						innerBlocks: [Template.block(Paragraph)],
						isActive: ["tone"],
						isDefault: true
					},
					{
						name: "warning",
						title: "Warning panel",
						icon: "warning",
						attributes: {tone: "warning", columns: 2},
						innerBlocks: [Template.block(Heading), Template.block(Paragraph)],
						scope: [Inserter, Transform],
						isActive: ["tone"]
					},
					{
						name: "quiet",
						title: "Quiet panel",
						icon: "hidden",
						attributes: {tone: "quiet"},
						scope: [Transform],
						isActive: ["tone"]
					}
				],
				edit: PanelViews.edit,
				save: PanelViews.save
			}),
			Blocks.staticBlock(Label, {
				title: "Label",
				category: Text,
				transforms: {
					from: [{block: LabelList, transform: LabelTransforms.firstOf}]
				},
				edit: LabelViews.edit,
				save: LabelViews.save
			}),
			Blocks.staticBlock(LabelList, {
				title: "Label list",
				category: Text,
				transforms: {
					from: [{block: Label, transform: LabelTransforms.merge}]
				},
				edit: LabelListViews.edit,
				save: LabelListViews.save
			}),
			Blocks.staticBlock(Frame, {
				title: "Frame",
				category: Design,
				edit: FrameViews.edit,
				save: FrameViews.save
			})
		]
	});
}
