package typed.cards.editor;

import typed.cards.Card;
import typed.cards.editor.CountStars;
import typed.cards.editor.TitleMeter;
import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.EditAttributes;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.block.PlainText;
import wordpress.hx.gutenberg.block.ServerPreview;
import wordpress.hx.gutenberg.browser.BrowserNode;
import wordpress.hx.gutenberg.components.Button;
import wordpress.hx.gutenberg.components.ToggleControl;
import wordpress.hx.gutenberg.i18n.I18n.__;
import wordpress.hx.gutenberg.react.ReactTypes.ReactNode;

/**
	The card's editor view; CardView.render draws the front end on the server,
	and the view shows that markup under its controls (ServerPreview), as the
	server renders it for the attributes being edited.
	Its label is translated with `__` from @wordpress/i18n, whose script
	handle only the editor-plugin and data-store catalogs map: the editor
	compile admits every catalog of the profile. CountStars is a React
	component written in TypeScript (CountStars.tsx), and TitleMeter one of an
	npm package.
**/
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
			<CountStars
				count={attributes.count}
				label="Item count"
				onCount={next -> EditAttributes.set(props, {count: next})}
				tone={attributes.highlighted ? StarTone.Loud : StarTone.Calm}
			/>
			<TitleMeter title={attributes.title} />
			<ToggleControl
				checked={attributes.highlighted}
				className="typed-card-editor__highlight"
				label={__("Highlighted", "typed-cards")}
				onChange={next -> EditAttributes.set(props, {highlighted: next})}
			/>
			{ServerPreview.of(props)}
		</div>;
	}

	/** Marks the editor page: the editor extensions script ran beside the block script. */
	public static function announce():Void {
		js.Browser.document.documentElement.setAttribute("data-typed-cards", "loaded");
	}

	/** A sidebar's content; its PluginSidebar needs wp-editor, which only the editor extensions script may load. */
	public static function panel():ReactNode {
		return <p class="typed-cards-panel">Typed cards sidebar</p>;
	}
}
