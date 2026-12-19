package shop.editor;

import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.EditAttributes;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.block.InnerBlocksProps;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.block.Template;
import wordpress.hx.gutenberg.browser.BrowserNode;
import wordpress.hx.gutenberg.components.Button;

/**
	Attribute values that the compiler checks, in both forms of
	`EditAttributes.set` and in a template: literals, a typed local, a local
	function whose parameter takes the attribute's type from the call, the
	result of a function given an enum constructor, a field of a nested
	record, a conditional, arithmetic, a type check, and arrays.
**/
final class EditValuesViews {
	static final LAYOUT = {grid: {columns: 3}};

	public static function deck(props:EditProps<Deck>):BrowserNode {
		final quiet = "quiet";
		final retone = tone -> EditAttributes.set(props, {tone: tone});
		return <div {...BlockProps.edit({className: "deck"})}>
			<Button onClick={_ -> EditAttributes.set(props, {tone: "loud", columns: 2, framed: true})}>Loud</Button>
			<Button onClick={_ -> EditAttributes.set(props, {tone: quiet, columns: LAYOUT.grid.columns})}>Quiet</Button>
			<Button onClick={_ -> retone(toneOf(Alert))}>Alert</Button>
			<Button onClick={_ -> EditAttributes.set(props, {
				columns: props.attributes.framed ? props.attributes.columns + 1 : 1,
				tone: ("plain" : String)
			})}>Wider</Button>
			<Button onClick={_ -> EditAttributes.set(props, attributes -> attributes.framed, !props.attributes.framed)}>Frame</Button>
			<div {...InnerBlocksProps.edit(props, {className: "deck__notes"}, {
				template: [Template.block(Note, {text: toneOf(Plain)}), Template.block(Note, {text: quiet})]
			})} />
		</div>;
	}

	public static function deckSave(props:SaveProps<Deck>):BrowserNode {
		return <div {...BlockProps.save({className: "deck"})}>
			<div {...InnerBlocksProps.save(props, {className: "deck__notes"})} />
		</div>;
	}

	public static function gauge(props:EditProps<Gauge>):BrowserNode {
		return <div {...BlockProps.edit({className: "gauge"})}>
			<Button onClick={_ -> EditAttributes.set(props, {marks: [], ratio: 1, open: true})}>Clear</Button>
			<Button onClick={_ -> EditAttributes.set(props, {
				marks: props.attributes.marks.concat([props.attributes.offset]),
				offset: -props.attributes.offset
			})}>Mark</Button>
		</div>;
	}

	public static function gaugeSave(props:SaveProps<Gauge>):BrowserNode {
		return <div {...BlockProps.save({className: "gauge"})} />;
	}

	static function toneOf(accent:GaugeAccent):String {
		return switch accent {
			case Plain: "plain";
			case Alert: "alert";
		};
	}
}
