import type { Metadata } from 'next';
import './globals.css';

export const metadata: Metadata = {
  title: 'Merchant Workspace | OdSaathi',
  description: 'Manage your storefront, orders, catalog, and availability on OdSaathi.',
  icons: { icon: '/merchant/odsaathi_logo.png' },
};

export default function RootLayout({
  children,
}: {
  children: React.ReactNode;
}) {
  return (
    <html lang="en" suppressHydrationWarning>
      <head>
        <script
          dangerouslySetInnerHTML={{
            __html: `(function(){try{var t=localStorage.getItem('odsaathi_theme');var d=t==='dark'||((!t||t==='system')&&window.matchMedia('(prefers-color-scheme:dark)').matches);document.documentElement.classList.toggle('dark',d);}catch(e){}})();`,
          }}
        />
      </head>
      <body className="font-sans bg-background min-h-screen text-slateText-main antialiased">
        {children}
      </body>
    </html>
  );
}
