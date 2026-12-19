package shop;

import shop.editor.Caption;
import shop.editor.CaptionViews;
import shop.editor.Tag;
import shop.editor.TagList;
import shop.editor.TagListViews;
import shop.editor.TagTransforms;
import shop.editor.TagViews;
import wordpresshx.WordPress;

/** A transform from a caption, whose text is rich text. **/
final class TransformsRichText {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Tag, {
				title: "Tag",
				category: Text,
				edit: TagViews.edit,
				save: TagViews.save
			}),
			Blocks.staticBlock(Caption, {
				title: "Caption",
				category: Text,
				transforms: {
					to: [
						{
							block: Tag,
							transform: TagTransforms.captionTag
						}
					]
				},
				edit: CaptionViews.edit,
				save: CaptionViews.save
			}),
			Blocks.staticBlock(TagList, {
				title: "Tag list",
				category: Text,
				edit: TagListViews.edit,
				save: TagListViews.save
			})
		]
	});
}
