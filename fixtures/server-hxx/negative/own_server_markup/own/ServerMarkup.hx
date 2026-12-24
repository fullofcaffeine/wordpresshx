package own;

/** Has the name of the trusted type, but takes any text. **/
abstract ServerMarkup(String) from String to EitherOrMarkup {}

typedef EitherOrMarkup = haxe.extern.EitherType<String, wordpress.hx.hxx.ServerMarkup>;
