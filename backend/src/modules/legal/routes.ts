import { readFileSync } from 'node:fs';
import type { FastifyInstance } from 'fastify';
import { marked } from 'marked';
import { notFound } from '../../lib/errors.js';

/**
 * Public legal pages. Apple (App Review Guideline 5.1.1) and Google Play (User Data policy)
 * require a privacy policy linked from the store listing and reachable inside the app, so the
 * app and both listings use these same URLs. The text lives in `legal/*.md`.
 */
const DOCS = ['privacy', 'terms', 'delete-account'] as const;
type Doc = (typeof DOCS)[number];

function page(markdown: string): string {
  const title = /^# (.+)$/m.exec(markdown)?.[1] ?? 'BookEthio';
  const body = marked.parse(markdown, { async: false });
  return `<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>${title}</title>
<style>
body{font-family:system-ui,-apple-system,"Segoe UI",Roboto,sans-serif;line-height:1.6;color:#1f2933;max-width:44rem;margin:0 auto;padding:1.5rem 1.25rem 3rem}
h1{font-size:1.6rem;line-height:1.25}h2{font-size:1.15rem;margin-top:2rem}
li{margin:.25rem 0}em{color:#52606d}
</style>
</head>
<body>
${body}</body>
</html>
`;
}

export function legalRoutes(app: FastifyInstance): void {
  // Read once at startup: the documents only change with a deploy.
  const pages = new Map<Doc, string>(
    DOCS.map((doc) => [
      doc,
      page(readFileSync(new URL(`../../../legal/${doc}.md`, import.meta.url), 'utf8')),
    ]),
  );

  app.get<{ Params: { doc: string } }>('/legal/:doc', async (request, reply) => {
    const html = pages.get(request.params.doc as Doc);
    if (html === undefined) throw notFound('Page not found');
    return reply
      .type('text/html; charset=utf-8')
      .header('cache-control', 'public, max-age=3600')
      .send(html);
  });
}
