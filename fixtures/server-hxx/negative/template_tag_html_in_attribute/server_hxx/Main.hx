package server_hxx;

import wordpress.hx.hxx.TemplateTagHtml;
import wordpress.hx.hxx.ServerMarkup;

class Main {
	public static function main():Void {}

	public static function render(content:TemplateTagHtml):ServerMarkup {
		return <div title={content}>{content}</div>;
	}
}
