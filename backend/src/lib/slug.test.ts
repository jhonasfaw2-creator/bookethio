import { expect, test } from 'vitest';
import { slugify } from './slug.js';

test('names become short lowercase share-link slugs', () => {
  expect(slugify('Bole Barber Studio!')).toBe('bole-barber-studio');
  expect(slugify('  A--B  ')).toBe('a-b');
  expect(slugify("Sara's Salon & Spa")).toBe('sara-s-salon-spa');
});

test('names with no Latin letters fall back to "business"', () => {
  expect(slugify('ቆንጆ ሳሎን')).toBe('business');
  expect(slugify('!!!')).toBe('business');
});

test('long names are cut to 40 characters without a trailing hyphen', () => {
  const slug = slugify('The Very Best Barber Shop In All Of Addis Ababa Bole Area');
  expect(slug.length).toBeLessThanOrEqual(40);
  expect(slug.endsWith('-')).toBe(false);
  expect(slug.startsWith('the-very-best')).toBe(true);
});

test('very long runs of punctuation are handled quickly', () => {
  const started = performance.now();
  expect(slugify(`${'-'.repeat(50_000)}a${' '.repeat(50_000)}`)).toBe('a');
  expect(performance.now() - started).toBeLessThan(200);
});
