package shop;

import shop.editor.Gauge;
import shop.editor.GaugeAccent;
import shop.editor.GaugeViews;
import wordpresshx.WordPress;

/** An isActive that names an attribute of the local role, which WordPress does not save. **/
final class VariationsActiveLocal {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Gauge, {
				title: "Gauge",
				category: Widgets,
				variations: [
					{
						name: "opened",
						title: "Open gauge",
						attributes: {open: true, accent: GaugeAccent.Alert},
						isActive: ["open"]
					}
				],
				edit: GaugeViews.edit,
				save: GaugeViews.save
			})
		]
	});
}
