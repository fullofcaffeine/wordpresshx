import { toneName } from "tone-names";

export function ToneLine({ tone }: { tone: string }) {
  return <p>{toneName(tone)}</p>;
}
