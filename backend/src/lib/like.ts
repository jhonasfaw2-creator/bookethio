/** A LIKE pattern matching `text` anywhere, literally: `%`, `_` and `\` lose their meaning. */
export const containsPattern = (text: string) => `%${text.replace(/[\\%_]/g, (c) => `\\${c}`)}%`;
