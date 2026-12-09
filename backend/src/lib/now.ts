/** The current time from the injected clock (tests), else the real time. */
export function nowFrom(deps: { now?: () => Date }): Date {
  return deps.now?.() ?? new Date();
}
