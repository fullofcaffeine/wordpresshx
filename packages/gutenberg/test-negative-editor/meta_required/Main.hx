import wordpress.hx.gutenberg.editor.PluginName;
import wordpress.hx.gutenberg.editor.PostMetaField;
import wordpress.hx.gutenberg.editor.PostMetaPanel;
import wordpress.hx.gutenberg.editor.PostTypeName;

private typedef Ticket = {
	final due:String;
}

class Main {
	static function main():Void {
		final fields:Array<PostMetaField<Ticket>> = [TextMeta("due", "Due", "", ticket -> ticket.due, value -> {due: value})];
		PostMetaPanel.register(PluginName.literal("ticket-meta"), PostTypeName.literal("ticket"), "Ticket", (settings:{}) -> {postId: 1, writable: ["due"]},
			fields);
	}
}
