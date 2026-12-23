// What Search needs of the words typed: folding, matching and marking them.

export interface SearchPart {
  text: string;
  marked: boolean;
}

interface SearchRange {
  start: number;
  end: number;
}

function foldSearch(text: string): string {
  // Sigma must fold the same way in whole titles and individual code points.
  return text.normalize('NFD').replace(/\p{M}/gu, '').toLowerCase().replace(/ς/g, 'σ');
}

function searchWords(query: string): string[] {
  return foldSearch(query).split(/\s+/).filter((word: string): boolean => word.length > 0);
}

/** Whether the text holds every word typed, whatever its case and accents. */
export function holdsWords(text: string, query: string): boolean {
  const words = searchWords(query);
  if (words.length === 0) return false;
  const folded = foldSearch(text);
  return words.every((word: string): boolean => folded.includes(word));
}

export function highlightSearch(text: string, query: string): SearchPart[] {
  if (text.length === 0) return [];
  const words = searchWords(query);
  if (words.length === 0) return [{ text, marked: false }];
  let folded = '';
  let offset = 0;
  const starts: number[] = [];
  const ends: number[] = [];
  let previousStart = 0;
  for (const point of text) {
    const part = foldSearch(point);
    const end = offset + point.length;
    // Keep accents attached to every folded unit of the preceding character, including Hangul syllables.
    if (part.length === 0) {
      for (let index = previousStart; index < ends.length; index++) ends[index] = end;
    } else {
      previousStart = ends.length;
    }
    for (let index = 0; index < part.length; index++) {
      starts.push(offset);
      ends.push(end);
    }
    folded += part;
    offset = end;
  }
  const ranges: SearchRange[] = [];
  for (const word of words) {
    let index = folded.indexOf(word);
    while (index >= 0) {
      ranges.push({ start: starts[index], end: ends[index + word.length - 1] });
      index = folded.indexOf(word, index + 1);
    }
  }
  ranges.sort((a: SearchRange, b: SearchRange): number => a.start - b.start);
  const merged: SearchRange[] = [];
  for (const range of ranges) {
    const previous = merged[merged.length - 1];
    if (previous !== undefined && range.start <= previous.end) previous.end = Math.max(previous.end, range.end);
    else merged.push(range);
  }
  const parts: SearchPart[] = [];
  offset = 0;
  for (const range of merged) {
    if (offset < range.start) parts.push({ text: text.slice(offset, range.start), marked: false });
    parts.push({ text: text.slice(range.start, range.end), marked: true });
    offset = range.end;
  }
  if (offset < text.length) parts.push({ text: text.slice(offset), marked: false });
  return parts;
}

export function conversationQueryReady(query: string): boolean {
  return Array.from(searchWords(query).join('')).length >= 2;
}
