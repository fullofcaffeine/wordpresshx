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
	record, a conditional, arithmetic, a type check, arrays, and enum
	constructors, also where only the attribute's type names their enum. The check
	also reads the values that a value ends with: type checks of typed
	values, the branches of a conditional, the cases of a switch, the last
	value of a block, both sides of `??`, and each item of an array literal
	or comprehension; a local that the condition compares with null is not
	null in its branch; a field of a local function's parameter takes its
	type from the call; and `Std.parseFloat`, which Haxe inlines, is a Float.
**/
final class EditValuesViews {
	static final LAYOUT = {grid: {columns: 3}};

	public static function deck(props:EditProps<Deck>):BrowserNode {
		final quiet = "quiet";
		final retone = tone -> EditAttributes.set(props, {tone: tone});
		final picked:Null<String> = props.attributes.framed ? null : quiet;
		final pick = choice -> EditAttributes.set(props, {tone: choice.label});
		return <div {...BlockProps.edit({className: "deck"})}>
			<Button onClick={_ -> EditAttributes.set(props, {tone: "loud", columns: 2, framed: true})}>Loud</Button>
			<Button onClick={_ -> EditAttributes.set(props, {tone: quiet, columns: LAYOUT.grid.columns})}>Quiet</Button>
			<Button onClick={_ -> retone(toneOf(Alert))}>Alert</Button>
			<Button onClick={_ -> EditAttributes.set(props, {
				columns: props.attributes.framed ? props.attributes.columns + 1 : 1,
				tone: ("plain" : String)
			})}>Wider</Button>
			<Button onClick={_ -> EditAttributes.set(props, attributes -> attributes.framed, !props.attributes.framed)}>Frame</Button>
			<Button onClick={_ -> EditAttributes.set(props, {
				tone: props.attributes.framed ? ("framed" : String) : switch props.attributes.columns {
					case 1: "solo";
					case _: quiet;
				},
				columns: {
					final wider = props.attributes.columns + 1;
					(wider : Int);
				}
			})}>Retone</Button>
			<Button onClick={_ -> EditAttributes.set(props, {tone: picked ?? "plain"})}>Pick</Button>
			<Button onClick={_ -> EditAttributes.set(props, attributes -> attributes.tone, picked != null ? picked : quiet)}>Keep</Button>
			<Button onClick={_ -> pick({label: "chosen"})}>Choose</Button>
			<div {...InnerBlocksProps.edit(props, {className: "deck__notes"}, {
				template: [
					Template.block(Note, {text: toneOf(Plain)}),
					Template.block(Note, {text: quiet}),
					Template.block(Note, {text: ("first" : String)}),
					Template.block(Note, {text: picked ?? "last"})
				]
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
			<Button onClick={_ -> EditAttributes.set(props, {accent: props.attributes.accent == Plain ? Alert : Plain, accents: [Alert]})}>Accent</Button>
			<Button onClick={_ -> EditAttributes.set(props, attributes -> attributes.accents, props.attributes.accents.concat([props.attributes.accent]))}>Accents</Button>
			<div {...InnerBlocksProps.edit(props, {className: "gauge__gauges"}, {template: [Template.block(Gauge, {accent: Alert, ratio: 1})]})} />
			<Button onClick={_ -> EditAttributes.set(props, {
				marks: [1, (props.attributes.offset : Int), props.attributes.open ? 2 : 3],
				ratio: (props.attributes.offset : Float)
			})}>Reset</Button>
			<Button onClick={_ -> EditAttributes.set(props, {marks: [for (mark in props.attributes.marks) mark + props.attributes.offset]})}>Shift</Button>
			<Button onClick={_ -> EditAttributes.set(props, {ratio: Std.parseFloat(Std.string(props.attributes.offset))})}>Parse</Button>
		</div>;
	}

	public static function gaugeSave(props:SaveProps<Gauge>):BrowserNode {
		return <div {...BlockProps.save({className: "gauge"})}>
			<div {...InnerBlocksProps.save(props, {className: "gauge__gauges"})} />
		</div>;
	}

	static function toneOf(accent:GaugeAccent):String {
		return switch accent {
			case Plain: "plain";
			case Alert: "alert";
		};
	}
}
