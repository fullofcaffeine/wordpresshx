package differential;

import haxe.ds.ArraySort;

typedef Entry = {
	final name:String;
	final count:Int;
}

/** `sort` where equal elements cannot be told apart, and ArraySort, which keeps their order. **/
final class Sorting {
	public static function show():Void {
		final names = ["b", "10", "9", "Z", "a", "é", "z", "", "a", "É", "😀", "\uffee"];
		final up = names.copy();
		up.sort((a, b) -> a < b ? -1 : a > b ? 1 : 0);
		final down = names.copy();
		down.sort(function(a, b) {
			if (a == b) {
				return 0;
			}
			return a > b ? -1 : 1;
		});
		final byLength = names.concat(["aaa", "bb", "aa"]);
		byLength.sort((a, b) -> a.length != b.length ? b.length - a.length : a < b ? -1 : a > b ? 1 : 0);
		Steps.print(up.join(" ") + "\n" + down.join(" ") + "\n" + byLength.join(" "));

		final numbers = [5, -3, 2147483647, 0, -2147483648, 5, 10, 9];
		numbers.sort((a, b) -> a < b ? -1 : a > b ? 1 : 0);
		Steps.print(numbers.map(number -> number + "").join(" "));
		final small = [3, 1, 2, 10];
		small.sort((a, b) -> b - a);
		Steps.print(small.map(number -> number + "").join(" "));

		final entries:Array<Entry> = [for (index in 0...40) entry(index)];
		ArraySort.sort(entries, (a, b) -> a.count - b.count);
		Steps.print(shown(entries));
		ArraySort.sort(entries, (a, b) -> a.count > b.count ? -1 : a.count < b.count ? 1 : 0);
		Steps.print(shown(entries));
		ArraySort.sort(entries,
			(first,
					second) ->
					first.name.charAt(0) != second.name.charAt(0) ? (first.name.charAt(0) < second.name.charAt(0) ? -1 : 1) : second.count - first.count);
		Steps.print(shown(entries));
		ArraySort.sort(entries, (first, second) -> {
			if (first.count < second.count) {
				return 1;
			}
			return first.count == second.count ? 0 : -1;
		});
		Steps.print(shown(entries));
		entries.reverse();
		Steps.print(shown(entries.slice(0, 5)));

		final words = [for (index in 0...30) ["pear", "Fig", "apple", "fig", "Plum"][index % 5]];
		ArraySort.sort(words, (a, b) -> a.toLowerCase() < b.toLowerCase() ? -1 : a.toLowerCase() > b.toLowerCase() ? 1 : 0);
		Steps.print(words.join(" "));
		final far = 4;
		final near = [1, 9, 3, 5, 4];
		ArraySort.sort(near, (a, b) -> a % far - b % far);
		Steps.print(near.map(number -> number + "").join(" "));
	}

	static function entry(index:Int):Entry {
		return {name: (index % 3 == 0 ? "a" : "b") + index, count: index * 7 % 5};
	}

	static function shown(entries:Array<Entry>):String {
		return [for (entry in entries) entry.name + ":" + entry.count].join(" ");
	}
}
