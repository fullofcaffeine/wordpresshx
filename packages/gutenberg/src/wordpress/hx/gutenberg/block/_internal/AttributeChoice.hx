package wordpress.hx.gutenberg.block._internal;

import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.components.SelectControlProps.SelectOption;

/**
	What `EditAttributes.selectControl` gives a `SelectControl`: every
	required prop but the label. The TypeScript type is written out, because
	Genes gives a structure with a field that starts with `__` the type `any`
	(wordpresshx-khj.1.175).
**/
@:ts.type("{readonly __next40pxDefaultSize: boolean, readonly onChange: (value: string) => void, readonly options: {readonly label: string, readonly value: string}[], readonly value: string}")
typedef ChoiceProps = {
	final __next40pxDefaultSize:Bool;
	final onChange:String->Void;
	final options:Array<SelectOption>;
	final value:String;
}

/** One constant of an enum abstract in a list: its translated label, its word and itself. */
typedef ChoiceItem<Value> = {
	final label:String;
	final word:String;
	final constant:Value;
}

/** The run time of `EditAttributes.selectControl`, whose macro writes the items from the attribute's type. */
class AttributeChoice {
	public static function props<Attributes, Value>(props:EditProps<Attributes>, items:Array<ChoiceItem<Value>>, read:Attributes->Value,
			write:(EditProps<Attributes>, Value) -> Void):ChoiceProps {
		final current = read(props.attributes);
		final shown = items.filter(item -> item.constant == current);
		return {
			__next40pxDefaultSize: true,
			onChange: word -> {
				for (item in items) {
					if (item.word == word) {
						write(props, item.constant);
					}
				}
			},
			options: [for (item in items) {label: item.label, value: item.word}],
			value: shown.length == 0 ? "" : shown[0].word
		};
	}
}
