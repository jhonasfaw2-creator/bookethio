/** True when a database call failed on a unique constraint (optionally a specific one). */
export function isUniqueViolation(err: unknown, constraint?: string): boolean {
  const cause = (err as { cause?: { code?: string; constraint_name?: string } } | null)?.cause;
  return cause?.code === '23505' && (!constraint || cause.constraint_name === constraint);
}
