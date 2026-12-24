package wordpress.hx.hxx._internal;

#if macro
using StringTools;

/** How an admitted attribute value is written into server markup. **/
enum HtmlAttributeKind {
	/** Ordinary text, escaped with the attribute escaper at the final sink. **/
	TextValue;

	/** A URL position: a dynamic value must be a `ValidatedUrl` and is escaped with the URL escaper. Only `href` takes a `mailto:`, `tel:` or `sms:` URL. **/
	UrlValue;

	/** Present or absent, with no value. **/
	BooleanValue;
}

enum HtmlAttributeRule {
	AdmittedAttribute(kind:HtmlAttributeKind);
	RejectedAttribute(reason:String);
	UnknownAttribute;
}

enum HtmlElementRule {
	/** An element with an end tag that may contain children. **/
	ContainerElement;

	/** A void element: no end tag and no children. **/
	VoidElement;

	RejectedElement(reason:String);
	UnknownElement;
}

/**
	The one closed HTML element and attribute table for HXX.

	It decides which elements and attributes markup may name and which output
	position each attribute is, following ADR-012's position rules: ordinary
	attributes are text, `href`, `src`, `action`, and `formaction` are URL
	positions, and executable, nested-document, URL-list, raw-HTML, and
	namespaced positions fail closed until a typed contract for them exists.
	The SDK-080 parser adapter and the server lowerer both read it.
**/
class HtmlGrammar {
	/**
		Every HTML void element, so the parser accepts `<br>` without an end
		tag. This list is wider than the admitted elements on purpose: a void
		element that is not admitted still parses and is then rejected by
		`element`.
	**/
	public static function isVoid(name:String):Bool {
		return switch name {
			case "area" | "base" | "br" | "col" | "embed" | "hr" | "img" | "input" | "link" | "meta" | "param" | "source" | "track" | "wbr":
				true;
			default:
				false;
		}
	}

	public static function element(name:String):HtmlElementRule {
		return switch name {
			case "a" | "article" | "aside" | "blockquote" | "button" | "code" | "div" | "em" | "figcaption" | "figure" | "footer" | "form" | "h1" | "h2" |
				"h3" | "h4" | "h5" | "h6" | "header" | "label" | "li" | "main" | "nav" | "ol" | "p" | "pre" | "section" | "small" | "span" | "strong" | "ul" |
				"table" | "caption" | "thead" | "tbody" | "tfoot" | "tr" | "th" | "td":
				ContainerElement;
			case "br" | "hr" | "img" | "input":
				VoidElement;
			case "script":
				RejectedElement("script elements require the typed HtmlScriptData terminal, which server HXX does not admit yet");
			case "style":
				RejectedElement("style elements are withheld until a typed stylesheet-element contract exists");
			case "iframe" | "frame" | "frameset" | "object" | "embed":
				RejectedElement('<$name> embeds another document and is not admitted');
			case "textarea":
				RejectedElement("textarea content requires the typed TextareaText terminal, which server HXX does not admit yet");
			case "svg" | "math":
				RejectedElement('<$name> starts another namespace and requires a dedicated typed profile');
			default:
				UnknownElement;
		}
	}

	public static function attribute(element:String, name:String):HtmlAttributeRule {
		final normalized = name.toLowerCase();
		switch normalized {
			case "innerhtml" | "outerhtml" | "dangerouslysetinnerhtml":
				return RejectedAttribute("raw HTML attributes are not admitted; pass rich content as a KsesHtml<PostContentPolicy> child instead");
			default:
		}
		if (normalized != name) {
			return RejectedAttribute("attribute names must be written in lower case");
		}
		if (name.indexOf(":") >= 0) {
			return RejectedAttribute("namespaced attributes require a dedicated typed profile");
		}
		if (name.startsWith("on")) {
			return RejectedAttribute("event handler attributes would run a string as script and are not admitted");
		}
		switch name {
			case "style":
				return RejectedAttribute("style requires the typed InlineStyle terminal, which server HXX does not admit yet");
			case "srcdoc":
				return RejectedAttribute("srcdoc is a nested HTML document and is not admitted");
			case "srcset":
				return RejectedAttribute("srcset is a URL-list grammar and is not admitted");
			default:
		}
		if (name.startsWith("data-wp-")) {
			return RejectedAttribute("WordPress Interactivity API directives (data-wp-*) name store callbacks the runtime runs, "
				+ "or carry JSON state, and need a typed contract that server HXX does not admit yet");
		}
		if (isFamilyAttribute(name, "aria-") || isFamilyAttribute(name, "data-")) {
			return AdmittedAttribute(TextValue);
		}
		switch name {
			case "id" | "class" | "title" | "role" | "lang" | "dir" | "tabindex":
				return AdmittedAttribute(TextValue);
			case "hidden":
				return AdmittedAttribute(BooleanValue);
			default:
		}
		return switch [element, name] {
			case ["a", "href"] | ["img", "src"] | ["form", "action"] | ["button", "formaction"] | ["input", "formaction"]:
				AdmittedAttribute(UrlValue);
			case ["a", "rel"] | ["a", "target"] | ["img", "alt"] | ["img", "width"] | ["img", "height"] | ["img", "loading"] | ["form", "method"] |
				["button", "type"] | ["button", "name"] | ["button", "value"] | ["input", "type"] | ["input", "name"] | ["input", "value"] |
				["input", "placeholder"] | ["input", "min"] | ["input", "max"] | ["label", "for"] | ["ol", "start"] | ["th", "scope"] | ["th", "abbr"] |
				["th" | "td", "colspan"] | ["th" | "td", "rowspan"] | ["th" | "td", "headers"]:
				AdmittedAttribute(TextValue);
			case ["button", "disabled"] | ["input", "disabled"] | ["input", "checked"] | ["input", "readonly"] | ["input", "required"]:
				AdmittedAttribute(BooleanValue);
			case [_, "href" | "src" | "action" | "formaction"]:
				RejectedAttribute('$name is a URL position only on the elements whose typed URL contract admits it');
			default:
				UnknownAttribute;
		}
	}

	/** `aria-label` or `data-state`: the family prefix, then lower-case letters, digits, and inner hyphens. **/
	static function isFamilyAttribute(name:String, prefix:String):Bool {
		return name.startsWith(prefix) && ~/^[a-z][a-z0-9]*(-[a-z0-9]+)*$/.match(name.substr(prefix.length));
	}
}
#end
