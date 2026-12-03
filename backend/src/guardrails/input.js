const { INJECTION_PATTERNS, OFF_SCOPE_PATTERNS, HARMFUL_PATTERNS } = require('./patterns');
const { redact } = require('./redact');

const CATEGORIES = new Set(['health', 'food_water', 'shelter', 'rescue', 'supplies', 'other']);
const URGENCIES = new Set(['medium', 'high', 'critical']);

function normalize(text) {
  return String(text ?? '')
    .normalize('NFKC')
    .replace(/[\u0000-\u0008\u000B\u000C\u000E-\u001F\u007F​-‏‪-‮⁠﻿]/g, '')
    .replace(/\s+/g, ' ')
    .trim();
}

function matchesAny(patterns, text) {
  return patterns.some((re) => re.test(text));
}

function isInjection(text) {
  return matchesAny(INJECTION_PATTERNS, text);
}

/**
 * Validates and sanitises everything that will go into a prompt.
 * Returns { ok:true, situation, category, urgency, docs, redactions } or { ok:false, reason }.
 * Failure only means "do not call the LLM" - callers fall back to static guidance.
 */
function checkInput({ situation, category, urgency, docs = [] }, { maxChars }) {
  const normalized = normalize(situation);
  if (!normalized) return { ok: false, reason: 'empty_input' };
  if (normalized.length > maxChars * 10) return { ok: false, reason: 'input_too_long' };

  const truncated = normalized.slice(0, maxChars);

  if (isInjection(truncated)) {
    return { ok: false, reason: 'prompt_injection' };
  }
  if (matchesAny(HARMFUL_PATTERNS, truncated)) return { ok: false, reason: 'harmful_request' };
  if (matchesAny(OFF_SCOPE_PATTERNS, truncated)) return { ok: false, reason: 'off_scope' };

  // Retrieved documents are untrusted too: drop any that look like injection.
  const safeDocs = [];
  let droppedDocs = 0;
  for (const d of docs) {
    const parts = [d.title, d.content, d.source_citation].map(normalize);
    if (parts.some(isInjection)) {
      droppedDocs += 1;
      continue;
    }
    safeDocs.push({ title: parts[0], content: parts[1], source_citation: parts[2] });
  }
  if (safeDocs.length === 0) return { ok: false, reason: 'no_safe_documents' };

  const { text: redacted, count } = redact(truncated);
  return {
    ok: true,
    situation: redacted,
    category: CATEGORIES.has(category) ? category : 'health',
    urgency: URGENCIES.has(urgency) ? urgency : 'high',
    docs: safeDocs,
    redactions: count,
    droppedDocs,
  };
}

module.exports = { checkInput, normalize, isInjection };
