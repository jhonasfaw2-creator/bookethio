const MAX_LENGTH = 40;

/**
 * A business name as a share-link slug: lowercase Latin letters, digits and single hyphens.
 * Names with no Latin letters (e.g. Amharic) become "business"; callers add a suffix if taken.
 */
export function slugify(name: string): string {
  const slug = name
    .toLowerCase()
    .normalize('NFKD')
    .replace(/[^a-z0-9]+/g, '-')
    .replace(/^-+|-+$/g, '')
    .slice(0, MAX_LENGTH)
    .replace(/-+$/, '');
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
