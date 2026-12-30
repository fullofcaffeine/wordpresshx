package fixture.blocks;

import fixture.editor.BannerEditor;
import fixture.editor.Board;
import fixture.editor.FAQItem;
import fixture.editor.NoteViews;
import fixture.markup.BannerView;
import fixture.markup.ShelfView;
import wordpresshx.WordPress;

/**
	Positive tracer: blocks. A dynamic block whose render function takes the
	attributes record and a settings class; static blocks whose attributes
	classes are in the editor package, read here by name only, or next to
	this class; a second dynamic block of the same attributes class under a
	name of its own; and a dynamic block whose loader reads posts for its
	render function; and one more of that attributes class whose render
	function also takes its context and inner content, with a stylesheet and
	a view script function. The views are imported by name: this compile sees
	the editor package as stubs and never types them.
**/
final class Site {
	public static final definition = WordPress.plugin({
		settings: [SettingsPage.of(BannerSettings)],
		blocks: [
			Blocks.dynamicBlock(Banner, {
				title: "Banner",
				category: Widgets,
				edit: BannerEditor.edit,
				render: BannerView.render
			}),
			Blocks.staticBlock(FAQItem, {
				title: "Question",
				category: Text,
				edit: NoteViews.edit,
				save: NoteViews.save
			}),
			Blocks.staticBlock(HTMLBlock, {
				title: "HTML",
				category: Text,
				edit: NoteViews.edit,
				save: NoteViews.save
			}),
			Blocks.staticBlock(Card2, {
				title: "Card",
				category: Text,
				edit: NoteViews.edit,
				save: NoteViews.save
			}),
			Blocks.dynamicBlock(Banner, {
				name: "hook-tracer/wide-banner",
				title: "Wide banner",
				category: Widgets,
				edit: BannerEditor.edit,
				render: BannerView.wide
			}),
			Blocks.dynamicBlock(Shelf, {
				title: "Shelf",
				context: BannerSettings,
				category: Widgets,
				edit: NoteViews.edit,
				load: ShelfLoader.newest,
				render: ShelfView.render
			}),
			Blocks.dynamicBlock(Shelf, {
				name: "hook-tracer/post-shelf",
				title: "Post shelf",
				category: Widgets,
				context: ShelfContext,
				style: "assets/post-shelf.css",
				viewScript: Board.watch,
				edit: NoteViews.edit,
				load: ShelfLoader.linked,
				render: ShelfView.inContext
			})
		]
	});
}
