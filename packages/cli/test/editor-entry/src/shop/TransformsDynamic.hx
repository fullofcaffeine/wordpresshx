package shop;

import shop.Banner;
import shop.editor.BannerEditor;
import shop.editor.Tag;
import shop.editor.TagList;
import shop.editor.TagListViews;
import shop.editor.TagTransforms;
import shop.editor.TagViews;
import shop.markup.BannerView;
import wordpresshx.WordPress;

/** Transforms on a dynamic block, which are not typed yet. **/
final class TransformsDynamic {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Tag, {
				title: "Tag",
				category: Text,
				edit: TagViews.edit,
				save: TagViews.save
			}),
			Blocks.dynamicBlock(Banner, {
				title: "Banner",
				category: Widgets,
				transforms: {
					to: [
						{
							block: Tag,
							transform: TagTransforms.listOf
						}
					]
				},
				edit: BannerEditor.edit,
				render: BannerView.render
			})
		]
	});
}
