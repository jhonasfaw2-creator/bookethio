import type { FastifyInstance } from 'fastify';
import type { AppDeps } from '../../app.js';
import { AppError } from '../../lib/errors.js';
import { PublicProvidersService } from '../providers/public.service.js';
import type { ProviderDetail } from '../providers/schemas.js';

/** The app's own link scheme: `bota://b/<slug>` opens a business in the app. */
export const APP_SCHEME = 'bota';

const ESCAPES: Record<string, string> = {
  '&': '&amp;',
  '<': '&lt;',
  '>': '&gt;',
  '"': '&quot;',
  "'": '&#39;',
};
/** Business owners write these texts: escape every one before it goes into HTML. */
export const escapeHtml = (text: string) => text.replace(/[&<>"']/g, (c) => ESCAPES[c] ?? c);

const etb = (n: number) =>
  `ETB ${n.toLocaleString('en-US', { minimumFractionDigits: 0, maximumFractionDigits: 2 })}`;

/** A stored photo path as a full address, for link previews. */
const absolute = (base: string, path: string | null) =>
  path === null ? null : /^https?:\/\//.test(path) ? path : `${base}${path}`;

/** The business page behind a share link, with Open Graph tags for link previews (ogp.me). */
export function businessPage(
  p: ProviderDetail,
  opts: { base: string; packageName: string },
): string {
  const url = `${opts.base}/b/${p.slug}`;
  const image = absolute(opts.base, p.coverUrl ?? p.logoUrl);
  const name = escapeHtml(p.name);
  const where = escapeHtml(`${p.categoryName} · ${p.location}`);
  const summary = escapeHtml(
    p.description?.slice(0, 200) ??
      `Book ${p.categoryName.toLowerCase()} at ${p.name} in ${p.location} on BOTA.`,
  );
  const rating =
    p.reviewCount > 0
      ? `★ ${p.rating.toFixed(1)} (${String(p.reviewCount)} review${p.reviewCount === 1 ? '' : 's'})`
      : 'New on BOTA';
  const services = p.services
    .map(
      (s) =>
        `<li><span>${escapeHtml(s.name)}<small>${String(s.durationMinutes)} min${
          s.depositETB !== null ? ` · ${etb(s.depositETB)} deposit to book` : ''
        }</small></span><b>${etb(s.priceETB)}</b></li>`,
    )
    .join('\n');
  const openApp = `${APP_SCHEME}://b/${p.slug}`;
  const store = `https://play.google.com/store/apps/details?id=${encodeURIComponent(opts.packageName)}`;
  return `<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>${name} · Book on BOTA</title>
<meta name="description" content="${summary}">
<link rel="canonical" href="${escapeHtml(url)}">
<meta property="og:type" content="website">
<meta property="og:site_name" content="BOTA">
<meta property="og:title" content="${name} · Book on BOTA">
<meta property="og:description" content="${summary}">
<meta property="og:url" content="${escapeHtml(url)}">
${image ? `<meta property="og:image" content="${escapeHtml(image)}">\n<meta name="twitter:card" content="summary_large_image">` : '<meta name="twitter:card" content="summary">'}
<style>
body{font-family:system-ui,-apple-system,"Segoe UI",Roboto,sans-serif;color:#1f2933;margin:0;background:#f7f7f8}
main{max-width:34rem;margin:0 auto;background:#fff;min-height:100vh}
.cover{width:100%;aspect-ratio:16/9;object-fit:cover;display:block;background:#e4e7eb}
.body{padding:1.25rem}
h1{font-size:1.5rem;margin:0 0 .25rem}
.muted{color:#616e7c;margin:.1rem 0}
ul{list-style:none;padding:0;margin:1.25rem 0}
li{display:flex;justify-content:space-between;gap:1rem;padding:.75rem 0;border-bottom:1px solid #eef0f2}
li small{display:block;color:#7b8794;font-size:.85rem}
.btn{display:block;text-align:center;padding:.9rem;border-radius:.75rem;font-weight:600;text-decoration:none;margin:.6rem 0}
.primary{background:#1b5e4a;color:#fff}.secondary{border:1px solid #cbd2d9;color:#1f2933}
</style>
</head>
<body>
<main>
${image ? `<img class="cover" src="${escapeHtml(image)}" alt="">` : ''}
<div class="body">
<h1>${name}</h1>
<p class="muted">${where}</p>
<p class="muted">${escapeHtml(rating)}</p>
${p.description ? `<p>${escapeHtml(p.description)}</p>` : ''}
<a class="btn primary" href="${escapeHtml(openApp)}">Book in the BOTA app</a>
<a class="btn secondary" href="${escapeHtml(store)}">Get BOTA</a>
<ul>
${services}
</ul>
${p.phone ? `<p class="muted">Call: <a href="tel:${escapeHtml(p.phone)}">${escapeHtml(p.phone)}</a></p>` : ''}
</div>
</main>
</body>
</html>
`;
}

/**
 * Share links (decision 29): `/b/:slug` is a business's page on the web, the link a business
 * shares and prints as a QR code. With the app installed, Android App Links open it in the app
 * instead (`/.well-known/assetlinks.json`, once the signing fingerprints are configured).
 */
export function shareRoutes(app: FastifyInstance, deps: AppDeps): void {
  const providers = new PublicProvidersService(deps);
  const base = deps.config.payments.publicBaseUrl ?? '';
  const { packageName, certFingerprints } = deps.config.androidApp;

  app.get<{ Params: { slug: string } }>('/b/:slug', async (request, reply) => {
    const slug = request.params.slug;
    if (!/^[a-z0-9-]{1,60}$/i.test(slug)) throw new AppError(404, 'NOT_FOUND', 'Page not found');
    const detail = await providers.detailBySlug(slug);
    return reply
      .type('text/html; charset=utf-8')
      .header('cache-control', 'public, max-age=300')
      .send(businessPage(detail, { base, packageName }));
  });

  // Digital Asset Links: tells Android this site's links may open the app directly.
  app.get('/.well-known/assetlinks.json', async (_request, reply) => {
    if (certFingerprints.length === 0) throw new AppError(404, 'NOT_FOUND', 'Not found');
    return reply.type('application/json').send([
      {
        relation: ['delegate_permission/common.handle_all_urls'],
        target: {
          namespace: 'android_app',
          package_name: packageName,
          sha256_cert_fingerprints: certFingerprints,
        },
      },
    ]);
  });
}
