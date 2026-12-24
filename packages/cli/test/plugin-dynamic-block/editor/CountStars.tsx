import { useState } from "react";

export type CountStarsProps = {
  count: number;
  label: string;
  tone?: "calm" | "loud";
  onCount: (count: number) => void;
};

/** One button for each count from 1 to 5; a star under the pointer shows as chosen, in this component's own state. */
export function CountStars({ count, label, tone = "calm", onCount }: CountStarsProps) {
  const [hovered, setHovered] = useState<number | null>(null);
  return (
    <div className={`count-stars is-${tone}`} role="group" aria-label={label} onMouseLeave={() => setHovered(null)}>
      {[1, 2, 3, 4, 5].map((value) => (
        <button
          key={value}
          type="button"
          aria-label={`${value} items`}
          aria-pressed={value === count}
          onMouseEnter={() => setHovered(value)}
          onClick={() => onCount(value)}
        >
          {value <= (hovered ?? count) ? "★" : "☆"}
        </button>
      ))}
    </div>
  );
}
