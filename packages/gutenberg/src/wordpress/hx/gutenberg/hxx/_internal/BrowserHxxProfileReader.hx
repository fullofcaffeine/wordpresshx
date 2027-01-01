package wordpress.hx.gutenberg.hxx._internal;

#if macro
import wordpress.hx.build._internal.JsonObjectReader;
import wordpress.hx.gutenberg.hxx._internal.BrowserHxxProfile.BrowserHxxCatalogData;
import wordpress.hx.gutenberg.hxx._internal.BrowserHxxProfile.BrowserHxxComponentProfile;
import wordpress.hx.gutenberg.hxx._internal.BrowserHxxProfile.BrowserHxxProfileData;

/**
	Read every field used by the HXX compiler. The same files carry provenance
	and other SDK capabilities, so the enclosing objects can have more fields.
**/
function profile(input:JsonObjectReader):BrowserHxxProfileData {
	final policy = input.object("policy", "WPX3202");
	return {
		schemaVersion: input.integer("schemaVersion", "WPX3202"),
		profileId: input.string("profileId", "WPX3202"),
		catalogRevision: input.string("catalogRevision", "WPX3202"),
		components: components(input),
		hooks: input.strings("hooks", "WPX3202"),
		policy: {
			rawJsxAllowed: policy.boolean("rawJsxAllowed", "WPX3202"),
			browserHxxRuntimeAllowed: policy.boolean("browserHxxRuntimeAllowed", "WPX3202"),
			openAttributeSpreadsAllowed: policy.boolean("openAttributeSpreadsAllowed", "WPX3202"),
			profileGeneratedOrCurated: policy.string("profileGeneratedOrCurated", "WPX3202")
		}
	};
}

function catalog(input:JsonObjectReader):BrowserHxxCatalogData {
	final policy = input.object("policy", "WPX3202");
	return {
		schemaVersion: input.integer("schemaVersion", "WPX3202"),
		profileId: input.string("profileId", "WPX3202"),
		catalogId: input.string("catalogId", "WPX3202"),
		catalogRevision: input.string("catalogRevision", "WPX3202"),
		components: components(input),
		policy: {
			privateApisAllowed: policy.boolean("privateApisAllowed", "WPX3202"),
			experimentalApisAllowed: policy.boolean("experimentalApisAllowed", "WPX3202"),
			componentCatalogGeneratedOrCurated: policy.string("componentCatalogGeneratedOrCurated", "WPX3202")
		}
	};
}

private function components(input:JsonObjectReader):Array<BrowserHxxComponentProfile> {
	final entries = input.array("components", "WPX3202");
	return [
		for (index in 0...entries.length) {
			final entry = JsonObjectReader.from(entries[index], 'components[$index]', "WPX3202");
			{
				tag: entry.string("tag", "WPX3202"),
				haxeType: entry.string("haxeType", "WPX3202"),
				propsType: entry.string("propsType", "WPX3202"),
				children: entry.string("children", "WPX3202"),
				request: entry.string("request", "WPX3202"),
				export: entry.string("export", "WPX3202")
			}
		}
	];
}
#end
