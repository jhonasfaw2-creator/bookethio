/**
 * Reads a business's exact spot from what an owner pastes: a Google Maps share link (short
 * `maps.app.goo.gl/…` or the full `google.com/maps/…` address) or plain "lat, lng" numbers.
 *
 * Google Maps puts the place in the address in a few documented and long-stable ways: the
 * place pin as `!3d<lat>!4d<lng>`, a searched point as `?q=<lat>,<lng>` (Maps URLs,
 * developers.google.com/maps/documentation/urls/get-started), and the map centre as
 * `@<lat>,<lng>,<zoom>z`. The pin is preferred: the centre can be off the shop.
 *
 * Short links are followed one redirect at a time, and only to Google's own map hosts, so
 * the server never fetches an address an owner chose (no request forgery).
 */

export interface Spot {
  lat: number;
  lng: number;
}

const MAP_HOSTS = [
  'maps.app.goo.gl',
  'goo.gl',
  'google.com',
  'www.google.com',
  'maps.google.com',
  'google.com.et',
  'www.google.com.et',
  'maps.google.com.et',
];

const NUM = String.raw`(-?\d{1,3}\.\d+)`;

function valid(lat: number, lng: number): Spot | null {
  if (!Number.isFinite(lat) || !Number.isFinite(lng)) return null;
  if (Math.abs(lat) > 90 || Math.abs(lng) > 180) return null;
  return { lat, lng };
}

/** The spot written in a Maps address or in plain text, or null. */
export function spotIn(text: string): Spot | null {
  const t = decodeURIComponent(text.trim()).replace(/\+/g, ' ');
  const patterns = [
    new RegExp(String.raw`!3d${NUM}!4d${NUM}`),
    new RegExp(String.raw`[?&](?:q|query|ll|destination|daddr)=(?:loc:)?${NUM},\s*${NUM}`),
    new RegExp(String.raw`/(?:place|search|dir/[^/]*)/${NUM},\s*${NUM}`),
    new RegExp(String.raw`@${NUM},${NUM}`),
    new RegExp(String.raw`^geo:${NUM},${NUM}`),
    new RegExp(String.raw`^${NUM}\s*,\s*${NUM}$`),
  ];
  for (const p of patterns) {
    const m = p.exec(t);
    if (m?.[1] && m[2]) {
      const spot = valid(Number(m[1]), Number(m[2]));
      if (spot) return spot;
    }
  }
  return null;
}

function mapHost(url: URL): boolean {
  return url.protocol === 'https:' && MAP_HOSTS.includes(url.hostname.toLowerCase());
}

/**
 * The spot behind [pasted], following short-link redirects on Google's map hosts only.
 * Null when nothing in it, or behind it, is a spot.
 */
export async function resolveMapsLink(
  pasted: string,
  fetchImpl: typeof fetch = fetch,
): Promise<Spot | null> {
  const direct = spotIn(pasted);
  if (direct) return direct;

  const found = /https?:\/\/\S+/.exec(pasted.trim());
  if (!found) return null;
  let url: URL;
  try {
    url = new URL(found[0]);
  } catch {
    return null;
  }
  for (let hop = 0; hop < 5; hop++) {
    if (!mapHost(url)) return null;
    const inUrl = spotIn(url.href);
    if (inUrl) return inUrl;
    let res: Response;
    try {
      res = await fetchImpl(url.href, {
        method: 'GET',
        redirect: 'manual',
        signal: AbortSignal.timeout(5000),
        headers: { 'User-Agent': 'BOTA-booking-app' },
      });
    } catch {
      return null;
    }
    const next = res.headers.get('location');
    if (res.status >= 300 && res.status < 400 && next) {
      try {
        url = new URL(next, url);
      } catch {
        return null;
      }
      continue;
    }
    if (!res.ok) return null;
    // Some full pages carry the pin only in their body.
    const body = (await res.text()).slice(0, 200_000);
    return spotIn(/!3d-?\d+\.\d+!4d-?\d+\.\d+/.exec(body)?.[0] ?? '');
  }
  return null;
}
