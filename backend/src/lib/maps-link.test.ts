import { describe, expect, test } from 'vitest';
import { resolveMapsLink, spotIn } from './maps-link.js';

const PIASSA = { lat: 9.0346, lng: 38.7525 };

describe('spotIn', () => {
  test('reads the place pin before the map centre', () => {
    expect(
      spotIn(
        'https://www.google.com/maps/place/Abebe+Barber/@9.0300,38.7500,17z/data=!3m1!4b1!4m6!3m5!1s0x0:0x0!8m2!3d9.0346!4d38.7525',
      ),
    ).toEqual(PIASSA);
  });
  test('reads ?q=, the map centre, geo: and plain numbers', () => {
    expect(spotIn('https://maps.google.com/?q=9.0346,38.7525')).toEqual(PIASSA);
    expect(spotIn('https://www.google.com/maps/@9.0346,38.7525,15z')).toEqual(PIASSA);
    expect(spotIn('geo:9.0346,38.7525')).toEqual(PIASSA);
    expect(spotIn('9.0346, 38.7525')).toEqual(PIASSA);
  });
  test('nothing that is not a spot', () => {
    expect(spotIn('Bole, near Edna Mall')).toBeNull();
    expect(spotIn('200.1, 38.2')).toBeNull();
  });
});

describe('resolveMapsLink', () => {
  const redirects =
    (map: Record<string, string>): typeof fetch =>
    (input) => {
      const url = typeof input === 'string' ? input : (input as URL).toString();
      const to = map[url];
      return Promise.resolve(
        to
          ? new Response(null, { status: 302, headers: { location: to } })
          : new Response('', { status: 404 }),
      );
    };

  test('follows a short share link to the pin', async () => {
    const fetchImpl = redirects({
      'https://maps.app.goo.gl/abc123':
        'https://www.google.com/maps/place/Shop/data=!4m2!3m1!1s0x0!8m2!3d9.0346!4d38.7525',
    });
    expect(await resolveMapsLink('Abebe Barber https://maps.app.goo.gl/abc123', fetchImpl)).toEqual(
      PIASSA,
    );
  });

  test('never follows a link off Google maps', async () => {
    let fetched = false;
    const fetchImpl: typeof fetch = () => {
      fetched = true;
      return Promise.resolve(new Response(''));
    };
    expect(await resolveMapsLink('https://example.com/maps?x=1', fetchImpl)).toBeNull();
    expect(await resolveMapsLink('http://maps.app.goo.gl/abc', fetchImpl)).toBeNull();
    expect(fetched).toBe(false);
  });

  test('stops when a redirect leaves Google maps', async () => {
    const fetchImpl = redirects({
      'https://maps.app.goo.gl/x': 'https://evil.example/9.0346,38.7525',
    });
    expect(await resolveMapsLink('https://maps.app.goo.gl/x', fetchImpl)).toBeNull();
  });
});
