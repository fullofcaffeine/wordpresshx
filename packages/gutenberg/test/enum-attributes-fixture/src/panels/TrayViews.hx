package panels;

import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.block.InnerBlocksProps;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.block.Template;
import wordpress.hx.gutenberg.browser.BrowserNode;

/** The tray's views. */
final class TrayViews {
	public static function edit(props:EditProps<Tray>):BrowserNode {
		return <div {...BlockProps.edit({className: "tray"})}>
			<div {...InnerBlocksProps.edit(props, {className: "tray__badges"}, {
				template: [Template.block(Badge, {tone: Danger, marks: [Star, Dot], label: "First"})]
			})} />
		</div>;
	}

	public static function save(props:SaveProps<Tray>):BrowserNode {
		return <div {...BlockProps.save({className: "tray"})}>
			<div {...InnerBlocksProps.save(props, {className: "tray__badges"})} />
		</div>;
	}
}
