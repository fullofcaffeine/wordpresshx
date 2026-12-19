package shop;

import shop.editor.Tag;
import shop.editor.TagList;
import shop.editor.TagListViews;
import shop.editor.TagTransforms;
import shop.editor.TagViews;
import wordpresshx.WordPress;

/** A transform into a tag list that the inserter does not list. **/
final class TransformsHiddenTarget {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Tag, {
				title: "Tag",
				category: Text,
				transforms: {
					to: [
						{
							block: TagList,
							transform: TagTransforms.listOf
						}
					]
				},
				edit: TagViews.edit,
				save: TagViews.save
			}),
			Blocks.staticBlock(TagList, {
				title: "Tag list",
				category: Text,
				supports: {inserter: false},
				edit: TagListViews.edit,
				save: TagListViews.save
			})
		]
	});
}
