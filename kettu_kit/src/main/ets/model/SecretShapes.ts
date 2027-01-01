// Text that looks like a credential, as the computers tell one. The address of a picture in a reply
// that holds one is not asked for by itself.

interface SecretShape {
  pattern: RegExp;
  /** Real keys and tokens mix letters and digits; words joined by dashes do not. */
  mixed: boolean;
}

const SHAPES: SecretShape[] = [
  { pattern: /-----BEGIN [A-Z0-9 ]*PRIVATE KEY-----/g, mixed: false },
  { pattern: /\bsk-[A-Za-z0-9_-]{20,}/g, mixed: true },
  { pattern: /\b(?:gh[opsur]_[A-Za-z0-9]{30,}|github_pat_[A-Za-z0-9_]{30,})/g, mixed: false },
  { pattern: /\bxox[abpr]-[A-Za-z0-9-]{10,}/g, mixed: false },
  { pattern: /\b(?:AKIA|ASIA)[0-9A-Z]{16}\b/g, mixed: false },
  { pattern: /\bAIza[0-9A-Za-z_-]{35}/g, mixed: false },
  { pattern: /\bglpat-[A-Za-z0-9_-]{20,}/g, mixed: false },
  // The header's bound keeps a long run of `eyJ` without a dot from taking quadratic time.
  { pattern: /\beyJ[A-Za-z0-9_-]{8,1024}\.eyJ[A-Za-z0-9_-]{8,}\./g, mixed: false },
  { pattern: /\bBearer\s+([A-Za-z0-9._~+/-]{20,})/g, mixed: true },
  {
    pattern: /\b[A-Za-z_]*(?:password|passwd|secret|token|api[_-]?key)["']?\s*[:=]\s*["'`]?([A-Za-z0-9._~+/-]{12,})/gi,
    mixed: true,
  },
];

/** Whether a text seems to hold a key, a token or a password. */
export function holdsSecretShape(text: string): boolean {
  for (const shape of SHAPES) {
    shape.pattern.lastIndex = 0;
    let match = shape.pattern.exec(text);
    while (match !== null) {
      const said = match[1] ?? match[0];
      if (!shape.mixed || (/[0-9]/.test(said) && /[A-Za-z]/.test(said))) return true;
      match = shape.pattern.exec(text);
    }
  }
  return false;
}
