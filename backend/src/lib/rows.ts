/** The one row a query must return (an aggregate, or a row this transaction just wrote). */
export function single<T>(rows: T[], onMissing: Error): T {
  const [row] = rows;
  if (row === undefined) throw onMissing;
  return row;
}
