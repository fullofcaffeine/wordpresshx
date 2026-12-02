package wordpress.hx.hxx._internal;

import wordpress.hx.output.KsesHtml;
import wordpress.hx.output.PostContentPolicy;
import wordpress.hx.output.ValidatedUrl;

/**
	The WordPress functions server HXX calls at each output position.

	The server HXX lowerer writes these calls; application code has no reason
	to. Each parameter type is the contract its position requires, so a URL
	sink cannot receive plain text and the KSES sink cannot receive an
	unbranded string. reflaxe.php emits each call as the root-qualified PHP
	function named here.
**/
extern class ServerSinks {
	/** Element text. **/
	@:phpGlobalFunction("esc_html")
	public static function text(value:String):String;

	/** An ordinary attribute value inside double quotes. **/
	@:phpGlobalFunction("esc_attr")
	public static function attribute(value:String):String;

	/** A URL attribute value inside double quotes. **/
	@:phpGlobalFunction("esc_url")
	public static function url(value:ValidatedUrl):String;

	/** Rich HTML filtered by the post-content KSES policy. **/
	@:phpGlobalFunction("wp_kses_post")
	public static function postContent(value:KsesHtml<PostContentPolicy>):String;
}
