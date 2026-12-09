# syntax=docker/dockerfile:1

# ---- base: Node + pnpm ----
FROM node:26-alpine AS base
RUN npm install -g --allow-scripts=pnpm pnpm@12.23.0 && npm cache clean --force
WORKDIR /app

# ---- deps: all dependencies (for building) ----
FROM base AS deps
COPY package.json pnpm-lock.yaml pnpm-workspace.yaml ./
RUN pnpm install --frozen-lockfile

# ---- build: compile TypeScript ----
FROM deps AS build
COPY tsconfig.json tsconfig.build.json ./
COPY src ./src
RUN pnpm build

# ---- prod-deps: runtime dependencies only ----
FROM base AS prod-deps
COPY package.json pnpm-lock.yaml pnpm-workspace.yaml ./
RUN pnpm install --frozen-lockfile --prod

# ---- runtime: small image, non-root user ----
FROM node:26-alpine AS runtime
ENV NODE_ENV=production
WORKDIR /app
COPY --from=prod-deps /app/node_modules ./node_modules
COPY --from=build /app/dist ./dist
COPY drizzle ./drizzle
COPY legal ./legal
COPY package.json ./
# Photos are written here; mount a volume on it so they survive a redeploy.
RUN mkdir -p /app/uploads && chown node:node /app/uploads
VOLUME /app/uploads
USER node
EXPOSE 3000
HEALTHCHECK --interval=30s --timeout=3s --start-period=10s \
  CMD wget -qO- http://127.0.0.1:3000/health || exit 1
CMD ["sh", "-c", "node dist/db/migrate.js && node dist/server.js"]
