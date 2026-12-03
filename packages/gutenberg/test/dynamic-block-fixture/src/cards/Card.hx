package cards;

import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.EditAttributes;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.block.PlainText;
import wordpress.hx.gutenberg.browser.BrowserNode;

/** The editor view of the dynamic card; the front end is rendered on the server. */
final class Card {
	public static function edit(props:EditProps<CardAttributes>):BrowserNode {
		return <div {...BlockProps.edit({className: "dynamic-card"})}>
			<PlainText
				ariaLabel="Card title"
				onChange={next -> EditAttributes.set(props, selected -> selected.title, next)}
				value={props.attributes.title}
			/>
		</div>;
	}
}
