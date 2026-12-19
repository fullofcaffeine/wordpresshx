package shop;

import shop.editor.Gauge;
import shop.editor.GaugeViews;
import wordpresshx.WordPress;

/** A string for an enum attribute. **/
final class VariationsEnumValue {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Gauge, {
				title: "Gauge",
				category: Widgets,
				variations: [
					{
						name: "alert",
						title: "Alert gauge",
						attributes: {accent: "alert"}
					}
				],
				edit: GaugeViews.edit,
				save: GaugeViews.save
			})
		]
	});
}
