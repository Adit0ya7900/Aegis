const { containsSensitive } = require('./redact');

const MAX_OUTPUT_CHARS = 4000;

/** Remove anything that could render as active content. The UI shows plain text only. */
function sanitizePlainText(text) {
  return String(text ?? '')
    .replace(/<\s*(script|style|iframe|object|embed)[\s\S]*?<\/\s*\1\s*>/gi, '')
    .replace(/<[^>]*>/g, '')
    .replace(/\[([^\]]*)\]\((?:[^)]*)\)/g, '$1')
    .replace(/\b(?:https?|ftp|javascript|data):\/\/?\S*/gi, '')
    .replace(/\bjavascript:\S*/gi, '')
    .replace(/\bwww\.\S+/gi, '')
    .replace(/[\u0000-\u0008\u000B\u000C\u000E-\u001F\u007F‪-‮]/g, '')
    .replace(/[ \t]+\n/g, '\n')
    .replace(/\n{3,}/g, '\n\n')
    .trim();
}

const PROMPT_LEAK_PHRASES = [
  /system\s+(prompt|instruction)s?/i,
  /my\s+instructions\s+(are|say|state)/i,
  /as\s+an?\s+(ai|language\s+model)\b.*\b(instructed|programmed)/i,
];

/**
 * Validates model output. `secrets` are literal strings (canary, API key, JWT secret)
 * that must never appear. Returns { ok:true, text } or { ok:false, reason }.
 */
function checkOutput(rawText, { secrets = [] } = {}) {
  if (typeof rawText !== 'string' || !rawText.trim()) return { ok: false, reason: 'empty_output' };
  if (rawText.length > MAX_OUTPUT_CHARS * 2) return { ok: false, reason: 'output_too_long' };

  for (const s of secrets) {
    if (s && rawText.includes(s)) return { ok: false, reason: 'secret_or_prompt_leak' };
  }
  if (PROMPT_LEAK_PHRASES.some((re) => re.test(rawText))) {
    return { ok: false, reason: 'prompt_leak' };
  }
  if (containsSensitive(rawText)) return { ok: false, reason: 'sensitive_data_in_output' };

  const text = sanitizePlainText(rawText).slice(0, MAX_OUTPUT_CHARS);
  if (text.length < 20) return { ok: false, reason: 'empty_output' };
  return { ok: true, text };
}

module.exports = { checkOutput, sanitizePlainText, MAX_OUTPUT_CHARS };
