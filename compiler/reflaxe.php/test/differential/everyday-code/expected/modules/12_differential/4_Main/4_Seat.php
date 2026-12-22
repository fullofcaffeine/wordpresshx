<?php

declare(strict_types=1);

class Hx_12_differential_4_Seat {
	public string $name;

	public string $row;

	public function label(): string {
		return $this->name . '/' . $this->row;
	}

	public function __construct(string $name, string $row) {
		if ( '' === $name ) {
			$this->name = 'free';
		} else {
			$this->name = $name;
		}
		$this->row = $this->name . $row;
		$this->show( 'made' );
	}

	public function show(string $text): void {
		$unused = Hx_12_differential_5_Steps::say( \ReflaxePhpStringRuntime::length( $text . $this->label() ) );
	}
}
