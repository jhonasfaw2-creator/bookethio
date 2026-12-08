import { and, asc, eq } from 'drizzle-orm';
import type { Db } from '../../db/client.js';
import { categories, type Category } from '../../db/schema.js';

export function listActiveCategories(db: Db): Promise<Category[]> {
  return db
    .select()
    .from(categories)
    .where(eq(categories.isActive, true))
    .orderBy(asc(categories.sortOrder), asc(categories.id));
}

/** The category, if it exists and is switched on; providers can only pick those. */
export async function findActiveCategory(db: Db, id: string): Promise<Category | undefined> {
  const [row] = await db
    .select()
    .from(categories)
    .where(and(eq(categories.id, id), eq(categories.isActive, true)));
  return row;
}
