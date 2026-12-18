package nested.cards.editor;

import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.EditAttributes;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.block.InnerBlocksProps;
import wordpress.hx.gutenberg.block.PlainText;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.browser.BrowserNode;

/** A card: its title, then the blocks it holds, in an element inside the card. */
final class CardViews {
	public static function edit(props:EditProps<Card>):BrowserNode {
		return <li {...BlockProps.edit({className: "card"})}>
			<PlainText
				ariaLabel="Card title"
				className="card__title"
				onChange={next -> EditAttributes.set(props, {title: next})}
				placeholder="Card title"
				value={props.attributes.title}
			/>
			<div {...InnerBlocksProps.edit(props, {className: "card__body"})} />
		</li>;
	}

	public static function save(props:SaveProps<Card>):BrowserNode {
		return <li {...BlockProps.save({className: "card"})}>
			<h3 class="card__title">{props.attributes.title}</h3>
			<div {...InnerBlocksProps.save(props, {className: "card__body"})} />
		</li>;
	}
}
