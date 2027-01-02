import wordpress.hx.gutenberg.editor.PluginName;
import wordpress.hx.gutenberg.editor.PostMetaField;
import wordpress.hx.gutenberg.editor.PostMetaPanel;
import wordpress.hx.gutenberg.editor.PostTypeName;

private class Ticket {
	final due:String;

	public function new(due:String) {
		this.due = due;
	}

	public function date():String {
		return due;
	}
}

class Main {
	static function main():Void {
		final fields:Array<PostMetaField<Ticket>> = [TextMeta("due", "Due", "", ticket -> ticket.date(), value -> new Ticket(value))];
		PostMetaPanel.register(PluginName.literal("ticket-meta"), PostTypeName.literal("ticket"), "Ticket", (settings:{}) -> {postId: 1, writable: ["due"]},
			fields);
	}
}
