'use client';

import { useEffect, useState } from 'react';
import { MapPin, Navigation } from 'lucide-react';
import { api, envelopeData } from '@/lib/api';

type RiderLocation = {
  latitude: number;
  longitude: number;
  accuracy_meters: number;
  recorded_at: string;
};

export function LiveRiderMap({ orderId }: { orderId: string }) {
  const [loc, setLoc] = useState<RiderLocation | null>(null);
  const mapsKey = process.env.NEXT_PUBLIC_GOOGLE_MAPS_API_KEY || '';

  useEffect(() => {
    let active = true;
    const load = () => {
      api
        .get(`/orders/${encodeURIComponent(orderId)}/rider-location`)
        .then((res) => {
          if (!active) return;
          const d = envelopeData<RiderLocation>(res);
          if (d?.latitude != null && d?.longitude != null) setLoc(d);
        })
        .catch(() => {});
    };
    load();
    const timer = setInterval(load, 15000);
    return () => {
      active = false;
      clearInterval(timer);
    };
  }, [orderId]);

  if (!loc) return null;

  return (
    <div className="mt-4 overflow-hidden rounded-xl border border-teal-100 bg-slate-50 dark:border-slate-800 dark:bg-[#0D1A28]">
      <div className="flex items-center justify-between px-4 py-2.5 text-xs font-semibold text-teal-900 dark:text-teal-200">
        <span className="flex items-center gap-1.5">
          <Navigation size={14} className="text-teal" /> Live Rider Tracking
        </span>
        <span className="text-[11px] text-slate-500 dark:text-slate-400">
          Updated {new Date(loc.recorded_at).toLocaleTimeString('en-IN', { timeStyle: 'short' })}
        </span>
      </div>
      {mapsKey ? (
        <iframe
          title="Live rider location"
          className="h-48 w-full border-0"
          loading="lazy"
          referrerPolicy="no-referrer-when-downgrade"
          src={`https://www.google.com/maps/embed/v1/place?key=${encodeURIComponent(mapsKey)}&q=${loc.latitude},${loc.longitude}&zoom=15`}
        />
      ) : (
        <div className="flex items-center gap-2 border-t border-teal-100 px-4 py-3 text-xs text-slate-600 dark:border-slate-800 dark:text-slate-300">
          <MapPin size={14} className="text-teal" />
          <span>
            Rider GPS: {loc.latitude.toFixed(5)}, {loc.longitude.toFixed(5)} (±{Math.round(loc.accuracy_meters)}m)
          </span>
        </div>
      )}
    </div>
  );
}
