package panels;

import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.EditAttributes;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.browser.BrowserNode;

/**
	The badge's views, and the transforms between badges and panels. The
	edit view uses no hook, so the runtime check calls it outside the editor.
**/
final class BadgeViews {
	/** The attributes object and the list of marks of each call, for the check that the same stored value gives the same result. */
	@:keep
	public static final seen:Array<Badge> = [];

	public static function edit(props:EditProps<Badge>):BrowserNode {
		seen.push(props.attributes);
		final setTone = tone -> EditAttributes.set(props, {tone: tone});
		final loud = props.attributes.tone == Tone.Danger;
		return <div className="badge">
			<span>{describe(props.attributes)}</span>
			<button type="button" className="literal" onClick={_ -> EditAttributes.set(props, {tone: Warning, label: "Literal"})}>Literal</button>
			<button type="button" className="selector" onClick={_ -> EditAttributes.set(props, attributes -> attributes.tone, Tone.Danger)}>Selector</button>
			<button type="button" className="local" onClick={_ -> setTone(loud ? Info : Danger)}>Local</button>
			<button type="button" className="same" onClick={_ -> EditAttributes.set(props, {tone: props.attributes.tone, marks: props.attributes.marks})}>Same</button>
			<button type="button" className="items" onClick={_ -> EditAttributes.set(props, {marks: [for (mark in props.attributes.marks) mark == Star ? Dot : Star]})}>Items</button>
			<button type="button" className="none" onClick={_ -> EditAttributes.set(props, {marks: []})}>None</button>
		</div>;
	}

	public static function save(props:SaveProps<Badge>):BrowserNode {
		return <div {...BlockProps.save({className: "badge"})}><span>{describe(props.attributes)}</span></div>;
	}

	static function describe(badge:Badge):String {
		return badge.label + (badge.tone == Tone.Info ? " is calm" : badge.tone == Tone.Warning ? " warns" : " alarms");
	}

	public static function fromPanel(panel:Panel):Badge {
		return {tone: panel.tone == Tone.Info ? Warning : panel.tone, marks: panel.marks, label: panel.title};
	}

	public static function toPanel(badges:Array<Badge>):Panel {
		return {
			tone: Lambda.exists(badges, badge -> badge.tone == Tone.Danger) ? Danger : Info,
			marks: [for (badge in badges) badge.tone == Tone.Info ? Dot : Star],
			title: [for (badge in badges) badge.label].join(" and ")
		};
	}
}
