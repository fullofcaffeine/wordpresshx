package wordpress.hx.output;

/**
	Rich HTML that will be filtered by the KSES policy `Policy` at the final
	sink.

	This is ADR-012's policy-branded rich HTML: the value holds the HTML as
	given, and the sink applies the policy, so `KsesHtml<PostContentPolicy>`
	becomes `wp_kses_post($value)` where server HXX writes it. `Kses` creates
	values; nothing converts them to or from `String`.
**/
abstract KsesHtml<Policy>(String) {}
