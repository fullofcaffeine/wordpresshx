<?php

declare(strict_types=1);

class Hx_12_differential_4_Main {
	public static function main(): void {
		echo Hx_12_differential_5_Cards::card( array(
			'dish'       => 'Soup',
			'minutes'    => 20,
			'vegetarian' => true,
		) ) . "\n";
		echo Hx_12_differential_5_Cards::card( array(
			'vegetarian' => false,
			'minutes'    => 95,
			'dish'       => 'Roast <beef> & \'jus\' "$x" \\',
		) ) . "\n";
		echo Hx_12_differential_5_Cards::card( array(
			'dish'       => 'é🚀 Crêpe',
			'minutes'    => -1,
			'vegetarian' => false,
		) ) . "\n";
		echo Hx_12_differential_5_Cards::card( array(
			'dish'       => '',
			'minutes'    => 2147483647,
			'vegetarian' => true,
		) ) . "\n";
		echo Hx_12_differential_5_Cards::titled( 'Menu', array(
			'dish'       => 'Tea',
			'minutes'    => 3,
			'vegetarian' => true,
		), 2, array(
			'hot',
			'quick',
		) ) . "\n";
		echo Hx_12_differential_5_Cards::titled( 'Empty', array(
			'dish'       => 'Water',
			'minutes'    => 0,
			'vegetarian' => true,
		), -7, array() ) . "\n";
		echo Hx_12_differential_5_Cards::forwarded( array(
			'dish'       => 'Stew',
			'minutes'    => 61,
			'vegetarian' => false,
		) ) . "\n";
		echo Hx_12_differential_5_Cards::pair( array(
			'dish'       => 'A',
			'minutes'    => 1,
			'vegetarian' => true,
		), array(
			'dish'       => 'B',
			'minutes'    => 2,
			'vegetarian' => false,
		) ) . "\n";
		echo Hx_12_differential_5_Cards::tagged( array(
			'x',
			'y & z',
		), array(
			'dish'       => 'Salad',
			'minutes'    => 5,
			'vegetarian' => true,
		) ) . "\n";
		echo Hx_12_differential_5_Cards::tagged( array(), array(
			'dish'       => 'Nothing',
			'minutes'    => 0,
			'vegetarian' => false,
		) ) . "\n";
		echo Hx_12_differential_5_Cards::timer( array(
			'label'   => Hx_12_differential_5_Cards::label( 'Bake' ),
			'minutes' => 45,
		) ) . "\n";
		echo Hx_12_differential_5_Cards::brief( array(
			'minutes' => 4,
			'dish'    => 'Toast',
		) ) . "\n";
		echo Hx_12_differential_5_Cards::ranked( array(
			'rank' => 1,
			'dish' => 'Soup',
		) ) . "\n";
		echo Hx_12_differential_5_Cards::joined( array(
			'dish' => 'Tea',
			'rank' => -2,
		) ) . "\n";
		echo Hx_12_differential_5_Cards::rebuilt( array(
			'dish'       => 'Pie',
			'minutes'    => 2147483647,
			'vegetarian' => false,
		) ) . "\n";
		echo Hx_12_differential_5_Cards::computed( 'Rice', 3 ) . "\n";
		echo Hx_12_differential_5_Cards::computed( 'Beans', 4 ) . "\n";
		echo Hx_12_differential_5_Cards::card( array(
			'minutes'    => Hx_12_differential_5_Trace::count( 7 ),
			'vegetarian' => Hx_12_differential_5_Trace::flag( true ),
			'dish'       => Hx_12_differential_5_Trace::mark( 'Ordered' ),
		) ) . "\n";
	}
}
