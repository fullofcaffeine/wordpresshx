package todo.readiness.editor;

import wordpress.hx.gutenberg.components.Button;
import wordpress.hx.gutenberg.components.ButtonProps.ButtonVariant;
import wordpress.hx.gutenberg.components.PanelBody;
import wordpress.hx.gutenberg.components.ToggleControl;
import wordpress.hx.gutenberg.i18n.I18n.__;
import wordpress.hx.gutenberg.react.DomTypes.HtmlButtonElement;
import wordpress.hx.gutenberg.react.Hooks.useState;
import wordpress.hx.gutenberg.react.ReactTypes.ReactMouseEvent;
import wordpress.hx.gutenberg.react.ReactTypes.ReactNode;

/**
	The sidebar's content: a review toggle and a publishing pace. The state is
	local to the sidebar and resets when the editor reloads. Site.hx names
	this view in `Editor.sidebar`, which adds the sidebar, its title and its
	entry in the editor's Options menu around it.
**/
final class Runway {
	static inline final TEXT_DOMAIN = "todo-readiness";

	public static function render():ReactNode {
		final reviewState = useState(false);
		final priorityState = useState(0);
		final reviewRequired = reviewState.value;
		final priorities = ["CALM", "FOCUSED", "URGENT"];
		final priority = priorities[priorityState.value];
		return <div class="wphx-readiness" data-state={reviewRequired ? "review" : "clear"} data-testid="wphx-readiness-sidebar">
			<style>{EditorStyles.css}</style>
			<header class="wphx-readiness__header">
				<span class="wphx-readiness__eyebrow">TODOSTUDIO / EDITOR CHECK</span>
				<strong>{priority}</strong>
				<p>{__("A typed publishing runway beside the work—not another settings maze.", TEXT_DOMAIN)}</p>
			</header>
			<PanelBody>
				<h2 class="wphx-readiness__panel-title">{__("Before this ships", TEXT_DOMAIN)}</h2>
				<ToggleControl
					checked={reviewRequired}
					help={reviewRequired ? __("A second set of eyes is now part of the runway.", TEXT_DOMAIN) : __("Publish without an editorial handoff.", TEXT_DOMAIN)}
					label={__("Require editorial review", TEXT_DOMAIN)}
					onChange={next -> reviewState.set(next)}
				/>
				<div class="wphx-readiness__priority">
					<span>{__("Current pace", TEXT_DOMAIN)}</span>
					<strong aria-live="polite" aria-atomic>{priority}</strong>
					<Button
						ariaLabel={__("Cycle publishing priority", TEXT_DOMAIN)}
						onClick={(event:ReactMouseEvent<HtmlButtonElement>) -> {
							event.preventDefault();
							priorityState.set((priorityState.value + 1) % priorities.length);
						}}
						variant={ButtonVariant.Secondary}
					>
						{__("Change pace", TEXT_DOMAIN)}
					</Button>
				</div>
			</PanelBody>
			<footer class="wphx-readiness__footer">
				<span>WP 7.0</span><span>HXX</span><span>NO PRIVATE APIS</span>
			</footer>
		</div>;
	}
}
