import wordpress.hx.gutenberg.editor.PluginName;
import wordpress.hx.gutenberg.editor.PostMetaControl;
import wordpress.hx.gutenberg.editor.PostMetaPanel;
import wordpress.hx.gutenberg.editor.PostTypeName;

private abstract Due(String) from String to String {}

class Main {
	static function main():Void {
		final fields:Array<PostMetaControl<Due>> = [Generated(TextMeta("due", "Due", "", due -> due, value -> value))];
		PostMetaPanel.registerWithControls(PluginName.literal("ticket-meta"), PostTypeName.literal("ticket"), "Ticket",
			(settings:{}) -> {postId: 1, writable: ["due"]}, fields);
	}
}
