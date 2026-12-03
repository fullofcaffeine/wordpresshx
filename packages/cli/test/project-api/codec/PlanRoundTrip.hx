import haxe.Resource;
import wordpresshx.cli.closedjson.JsonParser;
import wordpresshx.cli.closedjson.JsonValue;
import wordpresshx.plan.PluginPlanCodec;

/**
	Reads every plan resource with `PluginPlanCodec` and writes it again, one
	`<resource>\t<plan>` line each, in resource-name order. The macro writes
	plans in the Haxe interpreter and wphx reads them in Node, so
	test-project-api.py runs this on both and requires the same bytes.
**/
class PlanRoundTrip {
	static function main():Void {
		final names = Resource.listNames();
		names.sort((left, right) -> left < right ? -1 : left > right ? 1 : 0);
		final lines = [
			for (name in names)
				name + "\t" + PluginPlanCodec.write(PluginPlanCodec.read(planJson(JsonParser.parse(Resource.getString(name)))))
		];
		#if js
		js.Browser.console.log(lines.join("\n"));
		#else
		Sys.println(lines.join("\n"));
		#end
	}

	/** The same closed conversion as `PluginPlanReader.planJson`, which needs Node. */
	static function planJson(value:JsonValue):PlanJson {
		return switch value {
			case NullValue: PlanNull;
			case BoolValue(value): PlanBool(value);
			case NumberValue(source): PlanNumber(source);
			case StringValue(value): PlanString(value);
			case ArrayValue(values): PlanArray([for (item in values) planJson(item)]);
			case ObjectValue(fields): PlanObject([for (field in fields) {name: field.name, value: planJson(field.value)}]);
		};
	}
}
