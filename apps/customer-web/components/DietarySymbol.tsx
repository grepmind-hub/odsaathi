'use client';

export type DietaryType = 'veg' | 'non_veg' | 'egg' | 'vegan' | '';

const LABELS: Record<Exclude<DietaryType, ''>, { label: string; color: string }> = {
  veg: { label: 'Vegetarian', color: '#16A34A' },
  non_veg: { label: 'Non-vegetarian', color: '#DC2626' },
  egg: { label: 'Contains egg', color: '#D97706' },
  vegan: { label: 'Vegan', color: '#15803D' },
};

/**
 * FSSAI-style dietary classification icon:
 * - veg: green square with filled circle
 * - non_veg: red square with filled upward triangle
 * - egg: amber square with filled egg oval
 * - vegan: green square with filled leaf
 */
export function DietarySymbol({
  type,
  size = 16,
  showLabel = false,
  className = '',
}: {
  type?: string | null;
  size?: number;
  showLabel?: boolean;
  className?: string;
}) {
  if (!type || !(type in LABELS)) return null;
  const meta = LABELS[type as Exclude<DietaryType, ''>];

  return (
    <span
      className={`inline-flex items-center gap-1.5 ${className}`}
      title={meta.label}
      aria-label={meta.label}
    >
      <svg
        width={size}
        height={size}
        viewBox="0 0 20 20"
        fill="none"
        aria-hidden="true"
        className="shrink-0"
      >
        <rect
          x="1.5"
          y="1.5"
          width="17"
          height="17"
          rx="3.5"
          stroke={meta.color}
          strokeWidth="2"
        />
        {type === 'non_veg' ? (
          <polygon points="10,5.2 15,14.2 5,14.2" fill={meta.color} />
        ) : type === 'egg' ? (
          <ellipse cx="10" cy="10" rx="4" ry="5.2" fill={meta.color} />
        ) : type === 'vegan' ? (
          <path
            d="M5.5 14C5.2 8.2 9.2 5.4 14.6 5.4C14.6 10.8 11.8 14.6 5.5 14Z"
            fill={meta.color}
          />
        ) : (
          <circle cx="10" cy="10" r="4.5" fill={meta.color} />
        )}
      </svg>
      {showLabel && (
        <span className="text-xs font-semibold" style={{ color: meta.color }}>
          {meta.label}
        </span>
      )}
    </span>
  );
}
