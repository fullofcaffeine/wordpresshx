package shop;

import shop.editor.Tag;
import shop.editor.TagList;
import shop.editor.TagListViews;
import shop.editor.TagTransforms;
import shop.editor.TagViews;
import wordpresshx.WordPress;

/** A second transform of one tag after a first, which the editor always takes. **/
final class TransformsNeverUsedTwice {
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
							block: Tag,
							transform: TagTransforms.listOf
						},
						{
							block: Tag,
							transform: TagTransforms.doubled
						}
					]
				},
				edit: TagListViews.edit,
				save: TagListViews.save
			})
		]
	});
}
