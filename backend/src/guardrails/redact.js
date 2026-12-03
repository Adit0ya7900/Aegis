const { REDACTIONS } = require('./patterns');

/** Replace secrets/PII with placeholders. Returns { text, count }. */
function redact(input) {
  let text = String(input ?? '');
  let count = 0;
  for (const { label, re } of REDACTIONS) {
    text = text.replace(re, () => {
      count += 1;
      return `[${label}]`;
    });
  }
  return { text, count };
}

/** True if text still contains something redact() would remove. */
function containsSensitive(input) {
  const text = String(input ?? '');
  return REDACTIONS.some(({ re }) => {
    re.lastIndex = 0;
    const hit = re.test(text);
    re.lastIndex = 0;
    return hit;
  });
}

module.exports = { redact, containsSensitive };
