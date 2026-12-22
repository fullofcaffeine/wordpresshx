package shop;

import shop.editor.Gauge;
import shop.editor.GaugeViews;
import shop.editor.Tag;
import shop.editor.TagTransforms;
import shop.editor.TagViews;
import wordpresshx.WordPress;

/** Transforms from and to a gauge, whose accents are enum values: each compiles. **/
final class TransformsEnum {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Tag, {
				title: "Tag",
				category: Text,
				transforms: {
					from: [{block: Gauge, transform: TagTransforms.tagOfGauge}],
					to: [{block: Gauge, transform: TagTransforms.gaugesOf}]
				},
				edit: TagViews.edit,
				save: TagViews.save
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
