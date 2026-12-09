package todo.lab.editor;

import todo.lab.TodoDomain.SyncResult;
import todo.lab.TodoDomain.SyncStatus;
import wordpress.hx.gutenberg.components.Button;
import wordpress.hx.gutenberg.components.ButtonProps.ButtonVariant;
import wordpress.hx.gutenberg.components.PanelBody;
import wordpress.hx.gutenberg.components.ToggleControl;
import wordpress.hx.gutenberg.i18n.I18n.__;
import wordpress.hx.gutenberg.react.DomTypes.HtmlButtonElement;
import wordpress.hx.gutenberg.react.ReactTypes.ReactMouseEvent;
import wordpress.hx.gutenberg.react.ReactTypes.ReactNode;

/**
	The sidebar's content: three tasks, a review toggle, a run priority and a
	rehearsed sync, all read from and sent to the typed store. Site.hx names
	this view in `Editor.sidebar`, which adds the sidebar, its title and its
	entry in the editor's Options menu around it.
**/
final class TodoPanel {
	static inline final TEXT_DOMAIN = "todo-lab";

	public static function render():ReactNode {
		final state = TodoStore.useSnapshot();
		final commands = TodoStore.useCommands();
		final remaining = TodoStore.remaining(state);
		final shouldSucceed = state.syncStatus == SyncStatus.Error;
		final syncCopy = switch state.syncStatus {
			case Idle: __("Rehearse an asynchronous save without leaving the editor.", TEXT_DOMAIN);
			case Loading: __("Sending the typed command…", TEXT_DOMAIN);
			case Error: state.syncResult == SyncResult.OfflineRehearsal ? __("Offline rehearsal: no task data was lost.", TEXT_DOMAIN) : "";
			case Ready: state.syncResult == SyncResult.PreviewSynchronized ? __("Preview synchronized through the native registry.", TEXT_DOMAIN) : "";
		};

		return <section class="wphx-todo-lab" data-testid="wphx-todo-data-sidebar">
			<style>{DataStoreStyles.css}</style>
			<header class="wphx-todo-lab__header">
				<span class="wphx-todo-lab__eyebrow">TODOSTUDIO / NATIVE DATA</span>
				<h2>{__("A tiny board with a real spine.", TEXT_DOMAIN)}</h2>
				<p>{__("Every click crosses a closed Haxe action, a pure reducer, and WordPress’ own reactive registry.", TEXT_DOMAIN)}</p>
			</header>
			<div class="wphx-todo-lab__meter">
				<strong aria-live="polite" aria-atomic>{remaining}</strong>
				<span>{__("tasks remain", TEXT_DOMAIN)}</span>
			</div>
			<ul class="wphx-todo-lab__tasks">
				<for {task in state.tasks}>
					<li class="wphx-todo-lab__task" data-state={task.complete ? "complete" : "open"}>
						<Button
							ariaLabel={(task.complete ? __("Reopen ", TEXT_DOMAIN) : __("Complete ", TEXT_DOMAIN)) + task.title}
							onClick={(event:ReactMouseEvent<HtmlButtonElement>) -> {
								event.preventDefault();
								commands.toggleTask(task.id);
							}}
							variant={ButtonVariant.Tertiary}
						>{task.complete ? "✓" : ""}</Button>
						<span>{task.title}</span>
					</li>
				</for>
			</ul>
			<PanelBody>
				<ToggleControl
					checked={state.reviewRequired}
					help={state.reviewRequired ? __("A second set of eyes is part of this run.", TEXT_DOMAIN) : __("No handoff is required yet.", TEXT_DOMAIN)}
					label={__("Require editorial review", TEXT_DOMAIN)}
					onChange={_ -> commands.toggleReview()}
				/>
				<div class="wphx-todo-lab__priority">
					<span>{__("Run priority", TEXT_DOMAIN)}</span>
					<strong>{state.priority.toString()}</strong>
					<Button ariaLabel={__("Cycle run priority", TEXT_DOMAIN)} onClick={_ -> TodoStore.cyclePriority()} variant={ButtonVariant.Secondary}>
						{__("Change priority", TEXT_DOMAIN)}
					</Button>
				</div>
				<div class="wphx-todo-lab__sync" data-state={state.syncStatus.toString()} aria-live="polite">
					<p>{syncCopy}</p>
					<Button
						ariaLabel={shouldSucceed ? __("Retry preview synchronization", TEXT_DOMAIN) : __("Rehearse preview synchronization", TEXT_DOMAIN)}
						disabled={state.syncStatus == SyncStatus.Loading}
						isBusy={state.syncStatus == SyncStatus.Loading}
						onClick={_ -> commands.rehearseSync(shouldSucceed)}
						variant={ButtonVariant.Primary}
					>{shouldSucceed ? __("Retry sync", TEXT_DOMAIN) : __("Rehearse sync", TEXT_DOMAIN)}</Button>
				</div>
			</PanelBody>
			<footer class="wphx-todo-lab__footer">
				<span>{"REV " + state.revision}</span>
				<span>{"SUB " + TodoStore.subscriptionCount()}</span>
				<span>WP/DATA</span>
			</footer>
		</section>;
	}
}
