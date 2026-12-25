package task.panel.markup;

import task.panel.DayBadge;
import wordpress.hx.hxx.ServerMarkup;

/** The day badge on the front end. */
final class DayBadgeView {
	public static function render(badge:DayBadge):ServerMarkup {
		return <p class="day-badge">{opening(badge)}</p>;
	}

	static function opening(badge:DayBadge):String {
		return switch badge.day {
			case AnyDay: "Open every day";
			case Workday: "Open on workdays";
			case Weekend: "Open at the weekend";
		};
	}
}
