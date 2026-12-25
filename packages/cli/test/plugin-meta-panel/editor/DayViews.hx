package task.panel.editor;

import task.panel.Day;
import task.panel.DayBadge;
import task.panel.DayNote;

/** The views of the two blocks with a day, each with a list of the days in the block itself. */
final class DayViews {
	public static function editNote(props:EditProps<DayNote>):BrowserNode {
		return <div {...BlockProps.edit({})}>
			<SelectControl {...EditAttributes.selectControl(props, attributes -> attributes.day)} label={tr("Day of the note")} />
			<p className="day-note">{text(props.attributes.day)}</p>
		</div>;
	}

	public static function saveNote(props:SaveProps<DayNote>):BrowserNode {
		return <p {...BlockProps.save({className: "day-note"})}>{text(props.attributes.day)}</p>;
	}

	public static function editBadge(props:EditProps<DayBadge>):BrowserNode {
		return <div {...BlockProps.edit({})}>
			<SelectControl {...EditAttributes.selectControl(props, attributes -> attributes.day)} label={tr("Day of the badge")} />
			<p className="day-badge">{text(props.attributes.day)}</p>
		</div>;
	}

	static function text(day:Day):String {
		return switch day {
			case AnyDay: "Whenever";
			case Workday: "Monday to Friday";
			case Weekend: "Saturday or Sunday";
		};
	}
}
