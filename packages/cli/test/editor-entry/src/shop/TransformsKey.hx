package shop;

import shop.editor.Tag;
import shop.editor.TagList;
import shop.editor.TagListViews;
import shop.editor.TagTransforms;
import shop.editor.TagViews;
import wordpresshx.WordPress;

/** `transforms` with a key other than `from` and `to`. **/
final class TransformsKey {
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
					into: [
						{
							block: Tag,
							transform: TagTransforms.merge
						}
					]
				},
				edit: TagListViews.edit,
				save: TagListViews.save
			})
		]
	});
}
