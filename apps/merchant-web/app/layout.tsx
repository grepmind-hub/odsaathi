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
    <html lang="en">
      <body className="font-sans bg-background min-h-screen text-slateText-main antialiased">
        {children}
      </body>
    </html>
  );
}
