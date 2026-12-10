// A line diff for showing the assistant's proposed changes in the editor: [{op: 'same'|'del'|'add', lines}].
export function diffLines(a, b) {
  const A = a.split('\n');
  const B = b.split('\n');
  // Trim the shared start and end, so a small edit in a long script stays cheap.
  let start = 0;
  while (start < A.length && start < B.length && A[start] === B[start]) start++;
  let endA = A.length;
  let endB = B.length;
  while (endA > start && endB > start && A[endA - 1] === B[endB - 1]) endA--, endB--;
  const a2 = A.slice(start, endA);
  const b2 = B.slice(start, endB);
  const n = a2.length;
  const m = b2.length;
  const out = [];
  const push = (op, line) => {
    const last = out[out.length - 1];
    if (last?.op === op) last.lines.push(line);
    else out.push({ op, lines: [line] });
  };
  for (const l of A.slice(0, start)) push('same', l);
  if (n * m > 4_000_000) {
    for (const l of a2) push('del', l);
    for (const l of b2) push('add', l);
  } else {
    const lcs = Array.from({ length: n + 1 }, () => new Uint32Array(m + 1));
    for (let i = n - 1; i >= 0; i--) for (let j = m - 1; j >= 0; j--) lcs[i][j] = a2[i] === b2[j] ? lcs[i + 1][j + 1] + 1 : Math.max(lcs[i + 1][j], lcs[i][j + 1]);
    let i = 0;
    let j = 0;
    while (i < n || j < m) {
      if (i < n && j < m && a2[i] === b2[j]) push('same', a2[i++]), j++;
      else if (j < m && (i === n || lcs[i][j + 1] >= lcs[i + 1][j])) push('add', b2[j++]);
      else push('del', a2[i++]);
    }
  }
  for (const l of A.slice(endA)) push('same', l);
  return out;
}

export const changedLines = (hunks) => hunks.reduce((n, h) => n + (h.op === 'same' ? 0 : h.lines.length), 0);
