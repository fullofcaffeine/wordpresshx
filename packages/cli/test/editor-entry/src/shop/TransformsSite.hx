package shop;

import shop.Banner;
import shop.editor.BannerEditor;
import shop.editor.Deck;
import shop.editor.DeckViews;
import shop.editor.Tag;
import shop.editor.TagList;
import shop.editor.TagListViews;
import shop.editor.TagTransforms;
import shop.editor.TagViews;
import shop.editor.Tray;
import shop.editor.TrayViews;
import shop.markup.BannerView;
import wordpresshx.WordPress;

/**
	Block transforms: a tag becomes a tag list of one tag, several tags merge
	into one list, a list becomes a tag of its first label, a deck becomes a
	tray that keeps the deck's blocks, and a tag becomes a dynamic banner and
	a banner a tag, which the tag declares, as a dynamic block declares none.
**/
final class TransformsSite {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Tag, {
				title: "Tag",
				category: Text,
				transforms: {
					from: [{block: Banner, transform: TagTransforms.tagOfBanner}],
					to: [
						{block: TagList, transform: TagTransforms.listOf},
						{block: Banner, transform: TagTransforms.bannerOf}
					]
				},
				edit: TagViews.edit,
				save: TagViews.save
			}),
			Blocks.staticBlock(TagList, {
				title: "Tag list",
				category: Text,
				transforms: {
					from: [{block: Tag, transform: TagTransforms.merge}],
					to: [{block: Tag, transform: TagTransforms.first}]
				},
				edit: TagListViews.edit,
				save: TagListViews.save
			}),
			Blocks.staticBlock(Deck, {
				title: "Deck",
				category: Design,
				transforms: {
					to: [{block: Tray, transform: TagTransforms.trayOf}]
				},
				edit: DeckViews.edit,
				save: DeckViews.save
			}),
			Blocks.staticBlock(Tray, {
				title: "Tray",
				category: Design,
				edit: TrayViews.edit,
				save: TrayViews.save
			}),
			Blocks.dynamicBlock(Banner, {
				title: "Banner",
				category: Widgets,
				edit: BannerEditor.edit,
				render: BannerView.render
			})
		]
	});
}
