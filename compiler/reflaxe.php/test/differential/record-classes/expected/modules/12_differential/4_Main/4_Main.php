<?php

declare(strict_types=1);

class Hx_12_differential_4_Main {
	public static function main(): void {
		echo Hx_12_differential_5_Cards::card( array(
			'dish'       => 'Untitled "dish" $x \\ é🚀',
			'minutes'    => 15,
			'offset'     => -3,
			'vegetarian' => true,
			'servings'   => 2,
		) ) . "\n";
		echo Hx_12_differential_5_Cards::card( array(
			'dish'       => 'Soup',
			'minutes'    => 20,
			'offset'     => 0,
			'vegetarian' => false,
			'servings'   => 4,
		) ) . "\n";
		echo Hx_12_differential_5_Cards::card( array(
			'dish'       => 'Roast <beef> & \'jus\'',
			'minutes'    => 15,
			'offset'     => -3,
			'vegetarian' => false,
			'servings'   => 1,
		) ) . "\n";
		echo Hx_12_differential_5_Cards::card( array(
			'dish'       => 'Untitled "dish" $x \\ é🚀',
			'minutes'    => 15,
			'offset'     => -3,
			'vegetarian' => true,
			'servings'   => 3,
		) ) . "\n";
		echo Hx_12_differential_5_Cards::card( array(
			'dish'       => '',
			'minutes'    => 2147483647,
			'offset'     => -3,
			'vegetarian' => true,
			'servings'   => -1,
		) ) . "\n";
		echo Hx_12_differential_5_Cards::forwarded( array(
			'dish'       => 'Stew',
			'minutes'    => 15,
			'offset'     => -3,
			'vegetarian' => true,
			'servings'   => 6,
		) ) . "\n";
		echo Hx_12_differential_5_Cards::pair( array(
			'dish'       => 'A',
			'minutes'    => 15,
			'offset'     => -3,
			'vegetarian' => true,
			'servings'   => 1,
		), array(
			'dish'       => 'B',
			'minutes'    => 2,
			'offset'     => -3,
			'vegetarian' => true,
			'servings'   => 2,
		) ) . "\n";
		echo Hx_12_differential_5_Cards::mixed( 'Menu', array(
			'dish'       => 'Untitled "dish" $x \\ é🚀',
			'minutes'    => 15,
			'offset'     => -3,
			'vegetarian' => true,
			'servings'   => 2,
		), 7, array(
			'hot',
			'quick',
		), array(
			'text' => 'today',
		), array(
			'label' => Hx_12_differential_5_Cards::label( 'new' ),
			'rank'  => 1,
		) ) . "\n";
		echo Hx_12_differential_5_Cards::tagged( array(
			'x',
			'y & z',
		), array(
			'dish'       => 'Salad',
			'minutes'    => 15,
			'offset'     => -3,
			'vegetarian' => true,
			'servings'   => 1,
		) ) . "\n";
		echo Hx_12_differential_5_Cards::tagged( array(), array(
			'dish'       => 'Untitled "dish" $x \\ é🚀',
			'minutes'    => 15,
			'offset'     => -3,
			'vegetarian' => true,
			'servings'   => 0,
		) ) . "\n";
		echo Hx_12_differential_5_Cards::badge( array(
			'label' => Hx_12_differential_5_Cards::label( 'best' ),
			'rank'  => -2,
		) ) . "\n";
		echo Hx_12_differential_5_Cards::badge( array(
			'label' => Hx_12_differential_5_Cards::label( 'plain' ),
			'rank'  => 0,
		) ) . "\n";
		echo Hx_12_differential_5_Cards::computed( 'Rice', 3 ) . "\n";
		$greeter = new Hx_12_differential_7_Greeter( 'Hello' );
		echo $greeter->greet( 'Ana' ) . "\n";
		echo Hx_12_differential_5_Cards::card( array(
			'dish'       => Hx_12_differential_5_Trace::mark( 'Ordered' ),
			'minutes'    => Hx_12_differential_5_Trace::count( 7 ),
			'offset'     => -3,
			'vegetarian' => Hx_12_differential_5_Trace::flag( false ),
			'servings'   => Hx_12_differential_5_Trace::count( 2 ),
		) ) . "\n";
	}
}
