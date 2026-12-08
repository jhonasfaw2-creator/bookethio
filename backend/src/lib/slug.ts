const MAX_LENGTH = 40;

/**
 * A business name as a share-link slug: lowercase Latin letters, digits and single hyphens.
 * Names with no Latin letters (e.g. Amharic) become "business"; callers add a suffix if taken.
 */
export function slugify(name: string): string {
  // Split on anything that isn't a Latin letter or digit; no backtracking patterns.
  const words = name
    .toLowerCase()
    .normalize('NFKD')
    .split(/[^a-z0-9]+/)
    .filter(Boolean);
  let slug = words.join('-').slice(0, MAX_LENGTH);
  if (slug.endsWith('-')) slug = slug.slice(0, -1);
  return slug || 'business';
}

/**
 * Paths the website keeps for itself (store-required pages, the API, admin). A business whose
 * name turns into one of these gets a suffix, so its permanent link can never collide.
 */
export const RESERVED_SLUGS: ReadonlySet<string> = new Set([
  'about',
  'admin',
  'api',
  'app',
  'book',
  'business',
  'categories',
  'contact',
  'delete-account',
  'docs',
  'download',
  'help',
  'health',
  'login',
  'privacy',
  'privacy-policy',
  'providers',
  'signup',
  'support',
  'terms',
  'www',
]);
