package shop;

import shop.editor.Tag;
import shop.editor.TagList;
import shop.editor.TagListViews;
import shop.editor.TagTransforms;
import shop.editor.TagViews;
import wordpresshx.WordPress;

/** A second merging transform after a transform of one tag and a first merging one. **/
final class TransformsNeverUsedSplit {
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
							transform: TagTransforms.merge
						},
						{
							block: Tag,
							transform: TagTransforms.mergeReversed
						}
					]
				},
				edit: TagListViews.edit,
				save: TagListViews.save
			})
		]
	});
}
