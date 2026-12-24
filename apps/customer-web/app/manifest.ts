import type { MetadataRoute } from 'next';

export default function manifest(): MetadataRoute.Manifest {
  return {
    name: 'OdSaathi — Everything Nearby',
    short_name: 'OdSaathi',
    description: 'Local shops, food, groceries, doctors, services and transport near you.',
    start_url: '/customer/',
    scope: '/customer/',
    display: 'standalone',
    background_color: '#F3F7F8',
    theme_color: '#00545B',
    icons: [
      {
        src: '/customer/odsaathi_logo.png',
        sizes: '192x192',
        type: 'image/png',
        purpose: 'any',
      },
      {
        src: '/customer/odsaathi_icon_512.png',
        sizes: '512x512',
        type: 'image/png',
        purpose: 'any',
      },
    ],
  };
}
