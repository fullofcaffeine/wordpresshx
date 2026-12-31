package haxe.ds;

/** A project can shadow the standard specialization while still inheriting the Genes base. */
extern class StringMap<T> #if js extends genes.util.EsMap<String, T> #end implements haxe.Constraints.IMap<String, T> {
	public function new();
	public function copy():StringMap<T>;
	public function keyValueIterator():KeyValueIterator<String, T>;

	#if !js
	public function exists(key:String):Bool;
	public function set(key:String, value:T):Void;
	public function get(key:String):Null<T>;
	public function remove(key:String):Bool;
	public function keys():Iterator<String>;
	public function iterator():Iterator<T>;
	public function toString():String;
	public function clear():Void;
	#end
}
