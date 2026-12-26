package shop.charts.editor;

import shop.charts.editor.ChartKit;

final class ChartViews {
	public static function edit(props:EditProps<Chart>):BrowserNode {
		return <div {...BlockProps.edit({className: "shop-charts-chart"})}>
			<Sparkline values={[3, 5]} label={props.attributes.label} />
			<ToneLine tone="calm" />
		</div>;
	}

	public static function save(props:SaveProps<Chart>):BrowserNode {
		return <div {...BlockProps.save({className: "shop-charts-chart"})}>{props.attributes.label}</div>;
	}
}
