# ADR 0001: Backend stack (TypeScript, Fastify, Zod, Drizzle, PostgreSQL)

- Status: accepted
- Date: 2026-12-08

## Context

The original server was lost in a PC format. The recovered Flutter app is the only record of its API, and one comment in it shows the old server validated requests with Zod (TypeScript). The rebuilt server must serve iOS and Android users in Ethiopia and later talk to local payment providers (Telebirr, Chapa), SMS gateways and AI services.

## Decision

TypeScript (strict) on Node.js 26, with:
- **Fastify** for HTTP
- **Zod** for validation, also used to generate the OpenAPI docs
- **Drizzle ORM** with versioned SQL migrations
- **PostgreSQL 18**

We considered and rejected:
- **A Dart server:** one language with the app, but its payment, SMS and AI libraries are weak and it has fewer hosting options.
- **Supabase or Firebase:** the app expects its own REST API, so it would need rewriting, and the booking rules are awkward there.

## Consequences

- One mainstream ecosystem with SDKs for payments, SMS and AI.
- The booking rules can rely on PostgreSQL features, such as exclusion constraints against double bookings.
- Two languages in the repo (Dart and TypeScript). Shared contracts are enforced by contract tests, not shared code.
