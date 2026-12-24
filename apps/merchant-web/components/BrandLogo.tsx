import Image from 'next/image';

export function BrandLogo({ size, className, alt = 'OdSaathi' }: {
  size: number; className?: string; alt?: string;
}) {
  return <Image src="/merchant/odsaathi_logo.png" alt={alt} width={size} height={size} className={className} unoptimized />;
}
