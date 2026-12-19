package shop;

import shop.editor.Gauge;
import shop.editor.GaugeAccent;
import shop.editor.GaugeViews;
import wordpresshx.WordPress;

/** An isActive that names an array attribute, which the editor compares by identity. **/
final class VariationsActiveArray {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Gauge, {
				title: "Gauge",
				category: Widgets,
				variations: [
					{
						name: "marked",
						title: "Marked gauge",
						attributes: {marks: [1], accent: GaugeAccent.Alert},
						isActive: ["marks"]
					}
				],
				edit: GaugeViews.edit,
				save: GaugeViews.save
			})
		]
	});
}
