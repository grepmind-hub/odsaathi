/** @type {import('next').NextConfig} */
const nextConfig = {
  reactStrictMode: true,
  basePath: '/admin',
  async rewrites() {
    return [
      {
        source: '/api/v1/:path*',
        destination: `${process.env.API_PROXY_TARGET || 'http://api:8080/api/v1'}/:path*`,
        basePath: false,
      },
    ];
  },
  images: {
    // 9B.7: restricted optimizer hosts (was wildcard '**' — an open proxy).
    remotePatterns: [
      { protocol: 'https', hostname: 'api.abashyaka.com' },
      { protocol: 'https', hostname: 'images.unsplash.com' },
      { protocol: 'https', hostname: '**.abashyaka.com' },
    ],
  },
  // 9B.7 indexation policy: noindex until production flip (see customer-web).
  async headers() {
    if (process.env.NEXT_PUBLIC_INDEXABLE === 'true') return [];
    return [
      {
        source: '/:path*',
        headers: [{ key: 'X-Robots-Tag', value: 'noindex, nofollow' }],
      },
    ];
  },
}

module.exports = nextConfig
