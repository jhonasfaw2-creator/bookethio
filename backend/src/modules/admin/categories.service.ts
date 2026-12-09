import { asc, count, eq, max, sql } from 'drizzle-orm';
import type { AppDeps } from '../../app.js';
import type { Executor } from '../../db/client.js';
import { businesses, categories, type Category, type User } from '../../db/schema.js';
import { conflict, notFound } from '../../lib/errors.js';
import { nowFrom } from '../../lib/now.js';
import { single } from '../../lib/rows.js';
import { slugify } from '../../lib/slug.js';
import { recordAudit } from './audit.js';
import type { AdminCategoryResponse, CreateCategoryBody, UpdateCategoryBody } from './schemas.js';

async function withCounts(exec: Executor, id?: string): Promise<AdminCategoryResponse[]> {
  const counts = exec
    .select({ categoryId: businesses.categoryId, n: count().as('n') })
    .from(businesses)
    .groupBy(businesses.categoryId)
    .as('counts');
  const rows = await exec
    .select({ category: categories, n: sql<number>`coalesce(${counts.n}, 0)::int` })
    .from(categories)
    .leftJoin(counts, eq(counts.categoryId, categories.id))
    .where(id === undefined ? undefined : eq(categories.id, id))
    .orderBy(asc(categories.sortOrder), asc(categories.id));
  return rows.map(({ category: c, n }) => ({
    id: c.id,
    name: c.name,
    iconName: c.iconName,
    businessCount: n,
    isActive: c.isActive,
  }));
}

const EDITABLE = ['name', 'nameAm', 'iconName', 'isActive'] as const;

/** Adding, renaming and switching categories on or off. Ids never change. */
export class AdminCategoriesService {
  constructor(private readonly deps: AppDeps) {}

  private now(): Date {
    return nowFrom(this.deps);
  }

  list(): Promise<AdminCategoryResponse[]> {
    return withCounts(this.deps.db);
  }

  async create(admin: User, body: CreateCategoryBody): Promise<AdminCategoryResponse> {
    const id = slugify(body.name);
    const now = this.now();
    return this.deps.db.transaction(async (tx) => {
      const last = single(
        await tx
          .select({ n: sql<number>`coalesce(${max(categories.sortOrder)}, 0)::int` })
          .from(categories),
        new Error('aggregate returned no row'),
      );
      const [row] = await tx
        .insert(categories)
        .values({
          id,
          name: body.name,
          nameAm: body.nameAm ?? '',
          iconName: body.iconName,
          sortOrder: last.n + 1,
        })
        .onConflictDoNothing()
        .returning();
      if (!row) throw conflict('CATEGORY_EXISTS', `A category "${id}" already exists.`);
      await recordAudit(
        tx,
        { adminId: admin.id, action: 'CATEGORY_CREATED', entityType: 'CATEGORY', entityId: id },
        now,
      );
      return single(await withCounts(tx, id), notFound('Category not found'));
    });
  }

  async update(admin: User, id: string, body: UpdateCategoryBody): Promise<AdminCategoryResponse> {
    const now = this.now();
    return this.deps.db.transaction(async (tx) => {
      const [current] = await tx
        .select()
        .from(categories)
        .where(eq(categories.id, id))
        .for('update');
      if (!current) throw notFound('Category not found');

      const changes: Partial<Pick<Category, (typeof EDITABLE)[number]>> = {};
      const details: Record<string, { from: unknown; to: unknown }> = {};
      for (const field of EDITABLE) {
        const next = body[field];
        if (next !== undefined && next !== current[field]) {
          Object.assign(changes, { [field]: next });
          details[field] = { from: current[field], to: next };
        }
      }
      if (Object.keys(details).length > 0) {
        await tx.update(categories).set(changes).where(eq(categories.id, id));
        await recordAudit(
          tx,
          {
            adminId: admin.id,
            action: 'CATEGORY_UPDATED',
            entityType: 'CATEGORY',
            entityId: id,
            details,
          },
          now,
        );
      }
      return single(await withCounts(tx, id), notFound('Category not found'));
    });
  }
}
