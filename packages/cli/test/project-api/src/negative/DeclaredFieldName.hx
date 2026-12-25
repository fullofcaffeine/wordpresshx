package negative;

import wordpresshx.WordPress;

final class DeclaredFieldName {
	public static final price:FilterHook<(value:String) -> String> = Hook.declareFilter("acf/load_value/name=price");
}
