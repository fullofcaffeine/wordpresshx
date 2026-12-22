<?php

declare(strict_types=1);

class Hx_12_differential_6_Ticket {
	public string $title;

	public function announce(int $times, bool $open): void {
		for ( $_ = 0; $_ < $times; ++$_ ) {
			$unused = Hx_12_differential_5_Steps::say( $this->seats( $times, $open ) );
		}
	}

	public function first(int $size, string $name): string {
		return $name . $size;
	}

	public function isFor(string $other, int $least): bool {
		return ( $this->title === $other && $this->seats( 1, false ) > $least );
	}

	public function kind(int $count, ?string $text): ?string {
		return $count > 0 ? $text : null;
	}

	/**
	 * Takes each record parameter as an array of its fields, and each list of records as a list of such arrays.
	 *
	 * @param array<int, string> $names Read-only list of strings.
	 * @param array{minutes: int, open: bool, title: string} $dish Read-only record.
	 * @param array<int, array{minutes: int, open: bool, title: string}> $dishes Read-only list of records.
	 */
	public function listed(array $names, array $dish, array $dishes): string {
		return $this->title . \implode( '+', $names ) . $dish['minutes'] . \count( $dishes );
	}

	public function name(): string {
		return $this->title;
	}

	public function __construct(string $title) {
		$this->title = $title;
	}

	public function priced(int $price, string $currency, int $tax = 1): string {
		return $this->title . ': ' . \ReflaxePhpInt32Runtime::add( $price, $tax ) . ' ' . $currency;
	}

	public function seats(int $rows, bool $wide): int {
		return Hx_12_differential_10_Signatures::width( \ReflaxePhpInt32Runtime::multiply( $rows, \ReflaxePhpStringRuntime::length( $this->title ) ), $wide );
	}
}
