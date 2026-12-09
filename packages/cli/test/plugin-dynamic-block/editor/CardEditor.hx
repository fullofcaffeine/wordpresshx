package typed.cards.editor;

import typed.cards.Card;
import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.EditAttributes;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.block.PlainText;
import wordpress.hx.gutenberg.browser.BrowserNode;
import wordpress.hx.gutenberg.components.Button;

/** The card's editor view; CardView.render draws the front end on the server. */
final class CardEditor {
	public static function edit(props:EditProps<Card>):BrowserNode {
		final attributes = props.attributes;
		return <div {...BlockProps.edit({className: "typed-card-editor"})}>
			<PlainText
				ariaLabel="Card title"
				className="typed-card-editor__title"
				onChange={next -> EditAttributes.set(props, {title: next})}
				placeholder="Card title"
				value={attributes.title}
			/>
			<Button className="typed-card-editor__more" onClick={_ -> EditAttributes.set(props, {count: attributes.count + 1})}>Add item</Button>
			<Button className="typed-card-editor__highlight" onClick={_ -> EditAttributes.set(props, {highlighted: !attributes.highlighted})}>Toggle highlight</Button>
		</div>;
	}
}
