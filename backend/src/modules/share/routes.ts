import type { FastifyInstance } from 'fastify';
import type { AppDeps } from '../../app.js';
import { AppError } from '../../lib/errors.js';
import { PublicProvidersService } from '../providers/public.service.js';
import type { ProviderDetail } from '../providers/schemas.js';
import { BOOK_SCRIPT } from './book-script.js';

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
        `<li><button type="button" class="svc" aria-pressed="false" data-service="${escapeHtml(s.id)}" data-name="${escapeHtml(s.name)}" data-deposit="${
          s.depositETB !== null && s.depositETB > 0 ? escapeHtml(etb(s.depositETB)) : ''
        }"><span>${escapeHtml(s.name)}<small>${String(s.durationMinutes)} min${
          s.depositETB !== null && s.depositETB > 0 ? ` · ${etb(s.depositETB)} to book` : ''
        }</small></span><b>${etb(s.priceETB)}</b></button></li>`,
    )
    .join('\n');
  const openApp = `${APP_SCHEME}://b/${p.slug}`;
  const store = `https://play.google.com/store/apps/details?id=${encodeURIComponent(opts.packageName)}`;
  return `<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="theme-color" content="#914DE6">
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
*{box-sizing:border-box}
body{font-family:Inter,system-ui,-apple-system,"Segoe UI",Roboto,sans-serif;color:#222;margin:0;background:#fff;-webkit-text-size-adjust:100%}
main{max-width:34rem;margin:0 auto;min-height:100vh;padding-bottom:3rem}
.cover{width:100%;aspect-ratio:16/9;object-fit:cover;display:block;background:#F5F1FC}
.body{padding:1.25rem}
h1{font-size:1.6rem;margin:0 0 .25rem;letter-spacing:-.01em}
h2{font-size:1.15rem;margin:2rem 0 .75rem}
.muted{color:#6A6A6A;margin:.15rem 0;line-height:1.45}
.choice{margin:1.25rem 0 .5rem;padding:1rem;border-radius:1rem;background:#F5F1FC}
.choice p{margin:0 0 .75rem;font-weight:600}
.btn{display:block;width:100%;text-align:center;padding:.95rem;border-radius:999px;font:inherit;font-weight:600;text-decoration:none;margin:.5rem 0;border:0;cursor:pointer}
.primary{background:#914DE6;color:#fff}.primary:disabled{opacity:.5}
.ghost{background:#fff;color:#222;border:1px solid #ddd}
ul{list-style:none;padding:0;margin:0}
.svc{display:flex;justify-content:space-between;gap:1rem;width:100%;padding:.9rem .25rem;background:none;border:0;border-bottom:1px solid #eee;font:inherit;color:inherit;text-align:left;cursor:pointer}
.svc[aria-pressed=true]{background:#F5F1FC;border-radius:.75rem;border-bottom-color:transparent;padding-inline:.75rem}
.svc small{display:block;color:#6A6A6A;font-size:.85rem;margin-top:.15rem}
.row{display:flex;flex-wrap:wrap;gap:.5rem;margin:.25rem 0 .75rem}
.days{flex-wrap:nowrap;overflow-x:auto;padding-bottom:.25rem}
.chip{flex:none;padding:.6rem .95rem;border-radius:999px;border:1px solid #ddd;background:#fff;color:#222;font:inherit;font-size:.95rem;cursor:pointer}
.chip[aria-pressed=true]{background:#222;color:#fff;border-color:#222}
label{display:block;font-size:.85rem;color:#6A6A6A;margin:.75rem 0 .3rem}
input{width:100%;padding:.85rem 1rem;border:1px solid #ddd;border-radius:.75rem;font:inherit;font-size:1rem}
input:focus{outline:2px solid #914DE6;border-color:transparent}
.msg{color:#C62828;margin:.5rem 0}
.summary{font-weight:600;margin:0}
.code{font-size:2rem;font-weight:700;letter-spacing:.15em;margin:.75rem 0}
.done{text-align:center;padding:2rem 0}
a{color:#914DE6}.btn.ghost{color:#222}
</style>
</head>
<body>
<main>
${image ? `<img class="cover" src="${escapeHtml(image)}" alt="">` : ''}
<div class="body" id="book" data-provider="${escapeHtml(p.id)}">
<h1>${name}</h1>
<p class="muted">${where}</p>
<p class="muted">${escapeHtml(rating)}</p>
${p.description ? `<p class="muted">${escapeHtml(p.description)}</p>` : ''}

<section class="choice" id="choice">
<p>Two ways to book</p>
<button type="button" class="btn primary" id="book-here">Book now, here</button>
<a class="btn ghost" href="${escapeHtml(store)}">Get the BOTA app</a>
<a class="muted" href="${escapeHtml(openApp)}">Already have the app? Open it</a>
</section>

<section id="done" class="done" hidden>
<h2 id="done-title">You're booked</h2>
<p class="muted" id="done-text"></p>
<p class="code" id="done-code"></p>
<p class="muted">To cancel or move it, get the BOTA app and sign in with the same number.</p>
<a class="btn ghost" href="${escapeHtml(store)}">Get the BOTA app</a>
</section>

<section id="step-service">
<h2>1. Choose a service</h2>
<ul>
${services}
</ul>
</section>

<section id="step-time" hidden>
<h2>2. Choose a time</h2>
<div class="row days" id="days"></div>
<div class="row" id="times"></div>
<p class="muted" id="time-msg" hidden></p>
</section>

<section id="step-you" hidden>
<h2>3. Book</h2>
<p class="summary" id="summary"></p>
<p class="muted" id="deposit-line"></p>
<form id="phone-form" hidden>
<label for="phone">Your phone number</label>
<input id="phone" type="tel" inputmode="tel" autocomplete="tel" placeholder="09 11 23 45 67" required>
<button class="btn primary" type="submit">Send me a code</button>
</form>
<form id="code-form" hidden>
<label for="code">The 6-digit code we texted you</label>
<input id="code" inputmode="numeric" autocomplete="one-time-code" pattern="[0-9]{6}" maxlength="6" required>
<button class="btn primary" type="submit">Continue</button>
</form>
<form id="name-form" hidden>
<label for="name">Your name</label>
<input id="name" autocomplete="name" minlength="2" maxlength="60" required>
<button class="btn primary" type="submit">Book</button>
</form>
<form id="confirm-form" hidden>
<button class="btn primary" type="submit">Book this time</button>
</form>
<p class="msg" id="you-msg" hidden></p>
</section>

${p.phone ? `<p class="muted" style="margin-top:2rem">Questions? Call <a href="tel:${escapeHtml(p.phone)}">${escapeHtml(p.phone)}</a></p>` : ''}
</div>
</main>
<script src="/b/book.js" defer></script>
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

  // The quick-booking script for the page above (a file of its own for the CSP).
  app.get('/b/book.js', (_request, reply) =>
    reply
      .type('text/javascript; charset=utf-8')
      .header('cache-control', 'public, max-age=3600')
      .send(BOOK_SCRIPT),
  );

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
