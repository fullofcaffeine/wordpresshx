package shop;

import shop.editor.Tag;
import shop.editor.TagList;
import shop.editor.TagListViews;
import shop.editor.TagTransforms;
import shop.editor.TagViews;
import wordpresshx.WordPress;

/** `transforms.from` that is a function, not an array literal. **/
final class TransformsFromNotArray {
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
					from: TagTransforms.merge
				},
				edit: TagListViews.edit,
				save: TagListViews.save
			})
		]
	});
}
