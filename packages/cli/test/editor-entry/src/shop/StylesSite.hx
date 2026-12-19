package shop;

import shop.Banner;
import shop.editor.BannerEditor;
import shop.editor.Rack;
import shop.editor.RackViews;
import shop.markup.BannerView;
import wordpresshx.WordPress;

/**
	Block styles: a static rack with a default style and another, each named as
	a CSS class fragment and labelled, and a dynamic banner whose styles are
	single-quoted, one with `isDefault: false`, and whose default is named
	`default`.
**/
final class StylesSite {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Rack, {
				title: "Rack",
				category: Design,
				styles: [
					{name: "plain", label: "Plain", isDefault: true},
					{name: "framed_box-2", label: "Framed box"}
				],
				edit: RackViews.edit,
				save: RackViews.save
			}),
			Blocks.dynamicBlock(Banner, {
				title: "Banner",
				category: Widgets,
				styles: [
					{name: 'wide', label: 'Wide', isDefault: false},
					{name: "default", label: "Default", isDefault: true}
				],
				edit: BannerEditor.edit,
				render: BannerView.render
			})
		]
	});
}
