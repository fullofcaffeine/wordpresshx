package server_hxx;

import wordpress.hx.hxx.TemplateTagHtml;
import wordpress.hx.hxx.ServerMarkup;

class Main {
	public static function main():Void {}

	public static function render(name:String):ServerMarkup {
		final content:TemplateTagHtml = "<b>" + name + "</b>";
		return <div>{content}</div>;
	}
}
