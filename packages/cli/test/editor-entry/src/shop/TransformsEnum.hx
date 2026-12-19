package shop;

import shop.editor.Gauge;
import shop.editor.GaugeViews;
import shop.editor.Tag;
import shop.editor.TagList;
import shop.editor.TagListViews;
import shop.editor.TagTransforms;
import shop.editor.TagViews;
import wordpresshx.WordPress;

/** A transform from a gauge, whose accent is an enum. **/
final class TransformsEnum {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Tag, {
				title: "Tag",
				category: Text,
				transforms: {
					from: [
						{
							block: Gauge,
							transform: TagTransforms.tagOfGauge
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
