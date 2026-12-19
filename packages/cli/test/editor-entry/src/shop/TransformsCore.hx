package shop;

import shop.editor.Tag;
import shop.editor.TagList;
import shop.editor.TagListViews;
import shop.editor.TagTransforms;
import shop.editor.TagViews;
import wordpresshx.WordPress;

/** A transform from WordPress's paragraph, whose attributes are not typed yet. **/
final class TransformsCore {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Tag, {
				title: "Tag",
				category: Text,
				edit: TagViews.edit,
				save: TagViews.save
			}),
			Blocks.staticBlock(TagList, {
				title: "Tag list",
				category: Text,
				transforms: {
					from: [
						{
							block: Paragraph,
							transform: TagTransforms.listOf
						}
					]
				},
				edit: TagListViews.edit,
				save: TagListViews.save
			})
		]
	});
}
