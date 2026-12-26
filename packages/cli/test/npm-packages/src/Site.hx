package shop.charts;

import shop.charts.editor.Chart;
import shop.charts.editor.ChartViews;
import wordpresshx.WordPress;

/** A block whose editor view uses components from npm packages. */
final class Site {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Chart, {
				title: "Sales chart",
				category: Widgets,
				description: "A small chart.",
				edit: ChartViews.edit,
				save: ChartViews.save
			})
		]
	});
}
