import { sql, type AnyColumn, type SQL } from 'drizzle-orm';

/** A LIKE pattern matching `text` anywhere, literally: `%`, `_` and `\` lose their meaning. */
export const containsPattern = (text: string) => `%${text.replace(/[\\%_]/g, (c) => `\\${c}`)}%`;

/** `(a ILIKE pattern OR b ILIKE pattern …)`: true when any column contains `text`, literally. */
export function containsAny(text: string, columns: [AnyColumn, ...AnyColumn[]]): SQL {
  const pattern = containsPattern(text);
  return sql`(${sql.join(
    columns.map((c) => sql`${c} ilike ${pattern}`),
    sql` or `,
  )})`;
}
