import Image from 'next/image';

export function BrandLogo({ size, className, alt = 'OdSaathi', wordmark = false }: {
  size: number; className?: string; alt?: string; wordmark?: boolean;
}) {
  return <Image src={wordmark ? '/merchant/odsaathi_wordmark.png' : '/merchant/odsaathi_logo.png'} alt={alt}
    width={wordmark ? size * 3 : size} height={size} className={className} unoptimized />;
}
