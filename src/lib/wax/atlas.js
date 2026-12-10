// The glyph atlas text format used by the Fonts pane: optional "height N" and "advance N" lines, then one line per
// glyph: the character and its rows of 0/1, all the same width, e.g. "A 01110 10001 10001 11111 10001 10001 10001".
// Lines starting with # are comments.
export function parseAtlas(text) {
  let height = 0;
  let advance = 0;
  const glyphs = [];
  const lines = String(text ?? '').split('\n');
  for (let i = 0; i < lines.length; i++) {
    const line = lines[i].trim();
    if (!line || line.startsWith('#')) continue;
    const at = `Line ${i + 1}`;
    const [head, ...rest] = line.split(/\s+/);
    if (head === 'height' || head === 'advance') {
      const n = Number(rest[0]);
      if (!Number.isInteger(n) || n < 1 || n > 64) throw new Error(`${at}: ${head} must be a whole number from 1 to 64`);
      head === 'height' ? (height = n) : (advance = n);
      continue;
    }
    if ([...head].length !== 1) throw new Error(`${at}: a glyph line starts with one character, got “${head}”`);
    if (!rest.length) throw new Error(`${at}: “${head}” has no rows`);
    if (rest.some((r) => !/^[01]+$/.test(r))) throw new Error(`${at}: rows may only contain 0 and 1`);
    const width = rest[0].length;
    if (rest.some((r) => r.length !== width)) throw new Error(`${at}: every row of “${head}” must be ${width} wide`);
    if (height && rest.length !== height) throw new Error(`${at}: “${head}” has ${rest.length} rows, expected ${height}`);
    if (!height) height = rest.length;
    if (glyphs.some((g) => g.char === head)) throw new Error(`${at}: “${head}” is defined twice`);
    glyphs.push({ char: head, width, rows: rest });
  }
  if (!glyphs.length) throw new Error('No glyphs found');
  return { height, advance: advance || Math.max(...glyphs.map((g) => g.width)) + 1, glyphs };
}
