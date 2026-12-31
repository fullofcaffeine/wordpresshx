package recipes;

import recipes.Heat;
import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.browser.BrowserNode;

using recipes.Text;

/**
	The recipe card's views. The save view uses ordinary typed Haxe: components,
	helpers, an abstract with an operator and a conversion, an enum, a class
	with a getter and `toString`, a custom iterator, a regular expression,
	`using`, and array and string code on copies it makes.
**/
final class RecipeViews {
	static inline final BLOCK = "recipe-card";
	static final PREP:Minutes = 15;

	public static function edit(props:EditProps<RecipeCard>):BrowserNode {
		return <article {...BlockProps.edit({className: BLOCK})}>{props.attributes.title}</article>;
	}

	public static function save(props:SaveProps<RecipeCard>):BrowserNode {
		final card = props.attributes;
		// Neither alternative can hide an object with its own toString.
		final title:haxe.extern.EitherType<String, Int> = card.title;
		final tags = new TagList(card.tags);
		final ordered = tags.ordered();
		final total:Minutes = PREP + (card.minutes : Minutes);
		final perServing = props.attributes.minutes / props.attributes.servings;
		// Negating the ratio leaves NaN unchanged and must count as a read of the local.
		final portions = if (Math.isNaN(-perServing)) {
			"no estimate";
		} else if (Math.isFinite(perServing) && Std.isOfType(props.attributes.servings, Int)) {
			Std.string(new Serving(card.servings));
		} else {
			"servings unknown";
		};
		final classes = [BLOCK, BLOCK + "--" + card.title.slug()];
		if (heat(card.heat) != Mild) {
			((target:Array<String>) -> target.push(BLOCK + "--hot"))(classes);
		}
		final items = [for (name in ordered) {name: name, index: 0}];
		for (index in 0...items.length) {
			items[index].index = index;
		}
		return <article {...BlockProps.save({className: classes.join(" ")})}>
			<h2 class={BLOCK + "__title"}>{Text.titled(title)}</h2>
			<p class={BLOCK + "__meta"}>{(total : String) + " · " + portions}</p>
			<if {tags.count > 0}>
				<ul class={BLOCK + "__tags"}>
					<for {item in items}><Tag name={item.name} index={item.index} /></for>
				</ul>
			</if>
			<Chili heat={heat(card.heat)} />
		</article>;
	}

	static function heat(level:Int):Heat {
		return level <= 0 ? Mild : Hot(Std.int(Math.min(level, 3)));
	}

	static function Tag(props:{final name:String; final index:Int;}):BrowserNode {
		return <li class={'${BLOCK}__tag ${BLOCK}__tag--${props.index}'}>{props.name}</li>;
	}

	static function Chili(props:{final heat:Heat;}):BrowserNode {
		final marks = [];
		switch props.heat {
			case Mild:
			case Hot(level):
				for (step in new Countdown(level)) {
					final addMark = (target:Array<String>) -> target.push(step == 1 ? "*" : "+");
					addMark(marks);
				}
		}
		marks.reverse();
		return <span class={BLOCK + "__heat"}>{marks.length == 0 ? "mild" : marks.join("")}</span>;
	}
}
