package typed.cards.editor;

/** The props of the React component in CountStars.tsx; `wphx build` checks both files against each other. **/
typedef CountStarsProps = {
	final count:Int;
	final label:String;
	@:optional final tone:StarTone;
	final onCount:Int->Void;
}

enum abstract StarTone(String) to String {
	final Calm = "calm";
	final Loud = "loud";
}

@:jsRequire("src/typed/cards/editor/CountStars.tsx", "CountStars")
extern function CountStars(props:CountStarsProps):BrowserNode;
