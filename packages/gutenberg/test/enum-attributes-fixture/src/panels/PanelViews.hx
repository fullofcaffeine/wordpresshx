package panels;

import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.EditAttributes;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.browser.BrowserNode;

using haxe.EnumTools.EnumValueTools;

/**
	Reads and writes of enum attributes in ordinary Haxe: `==`, `!=`,
	`switch`, `match`, `getIndex`, `indexOf`, a loop, a helper that takes the whole
	attributes object, and both forms of `EditAttributes.set`.
**/
final class PanelViews {
	public static function edit(props:EditProps<Panel>):BrowserNode {
		final attributes = props.attributes;
		return <section {...BlockProps.edit({className: "panel"})}>
			<p class="panel__state">{describe(attributes)}</p>
			<button type="button" className="panel__next" onClick={_ -> advance(props)}>Next tone</button>
			<button type="button" className="panel__star" onClick={_ -> star(props)}>Add star</button>
		</section>;
	}

	public static function save(props:SaveProps<Panel>):BrowserNode {
		return <section {...BlockProps.save({className: "panel"})}><p class="panel__state">{describe(props.attributes)}</p></section>;
	}

	public static function legacySave(props:SaveProps<OldPanel>):BrowserNode {
		final volume = props.attributes.mood == Mood.Loud ? "loud" : "quiet";
		return <p {...BlockProps.save({className: volume})}>{props.attributes.title}</p>;
	}

	public static function migrate(old:OldPanel):Panel {
		return {
			tone: old.mood.getIndex() == Mood.Loud.getIndex() ? Danger : Info,
			marks: [
				for (mood in old.moods)
					switch mood {
						case Calm:
							Dot;
						case Loud:
							Star;
					}
			],
			title: old.title
		};
	}

	/** The attributes in words, each word from another way to read an enum. */
	public static function describe(panel:Panel):String {
		final word = switch panel.tone {
			case Info: "info";
			case Warning: "warning";
			case Danger: "danger";
		};
		final urgent = panel.tone.getIndex() == Tone.Danger.getIndex() ? "urgent" : "ordinary";
		final marked = panel.tone.match(Warning | Danger) ? "marked" : "plain";
		var stars = 0;
		for (mark in panel.marks) {
			if (mark != Mark.Dot) {
				stars++;
			}
		}
		final dotted = panel.marks.indexOf(Mark.Dot) >= 0 ? "dotted" : "undotted";
		return '${panel.title}: $word, $urgent, $marked, $stars of ${panel.marks.length} stars, $dotted';
	}

	/** Writes in a function's own statements, where TypeScript checks the emitted object against the attributes. */
	static function advance(props:EditProps<Panel>):Void {
		EditAttributes.set(props, {tone: next(props.attributes.tone), title: props.attributes.title});
	}

	static function star(props:EditProps<Panel>):Void {
		EditAttributes.set(props, selected -> selected.marks, props.attributes.marks.concat([Star]));
	}

	static function next(tone:Tone):Tone {
		return switch tone {
			case Info: Warning;
			case Warning: Danger;
			case Danger: Info;
		};
	}
}
