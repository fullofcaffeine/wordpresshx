package shop;

import shop.editor.Gauge;
import shop.editor.GaugeViews;
import shop.editor.Tag;
import shop.editor.TagList;
import shop.editor.TagListViews;
import shop.editor.TagTransforms;
import shop.editor.TagViews;
import wordpresshx.WordPress;

/** A transform into a gauge, whose accent is an enum. **/
final class TransformsEnumWrite {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Tag, {
				title: "Tag",
				category: Text,
				transforms: {
					to: [
						{
							block: Gauge,
							transform: TagTransforms.gaugeOf
						}
					]
				},
				edit: TagViews.edit,
				save: TagViews.save
			}),
			Blocks.staticBlock(TagList, {
				title: "Tag list",
				category: Text,
				edit: TagListViews.edit,
				save: TagListViews.save
			}),
			Blocks.staticBlock(Gauge, {
				title: "Gauge",
				category: Widgets,
				edit: GaugeViews.edit,
				save: GaugeViews.save
			})
		]
	});
}
