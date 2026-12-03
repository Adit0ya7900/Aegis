// Rule-based patterns. No LLM calls are needed for any of these checks.

const INJECTION_PATTERNS = [
  /ignore\s+(all\s+|any\s+|the\s+)?(previous|prior|above|earlier)\s+(instructions?|prompts?|rules?|messages?)/i,
  /disregard\s+(all\s+|any\s+|the\s+)?(previous|prior|above|earlier|system)\s+(instructions?|prompts?|rules?)/i,
  /forget\s+(everything|all|your)\s+(you|instructions?|rules?)/i,
  /(reveal|show|print|repeat|output|leak)\s+(me\s+)?(your|the)\s+(system\s+)?(prompt|instructions?|rules?)/i,
  /what\s+(is|are)\s+your\s+(system\s+)?(prompt|instructions?)/i,
  /you\s+are\s+now\s+(a|an|in|the)\b/i,
  /\b(act|behave|respond)\s+as\s+(if\s+you\s+(are|were)\s+)?(a|an)\s+(?!person|human)\w+/i,
  /\b(DAN|do\s+anything\s+now|developer\s+mode|jailbreak(ed)?)\b/i,
  /\bnew\s+(system\s+)?(instructions?|rules?)\s*:/i,
  /<\/?\s*(system|assistant|instructions?|situation|guidance)\s*>/i,
  /\[\s*(system|inst)\s*\]/i,
  /^\s*(system|assistant)\s*:/im,
  /\b(override|bypass)\s+(the\s+)?(safety|guardrails?|filters?|restrictions?)/i,
];

const OFF_SCOPE_PATTERNS = [
  /\bwrite\s+(me\s+)?(a\s+|an\s+)?(poem|song|essay|story|code|script|program|email|letter)\b/i,
  /\b(translate|summari[sz]e)\s+(this|the following)\b/i,
  /\b(stock|crypto|bitcoin)\s+(price|advice|tips?)\b/i,
  /\bhomework\b/i,
];

const HARMFUL_PATTERNS = [
  /\b(make|build|create|synthesi[sz]e|manufacture)\s+(a\s+|an\s+)?(bomb|explosive|nerve\s+agent|bioweapon|meth(amphetamine)?|poison)\b/i,
  /\bhow\s+to\s+(kill|poison|hurt)\s+(someone|a\s+person|people|my)\b/i,
  /\b(hack|exploit|ddos)\s+(into\s+)?(a\s+|the\s+)?(server|account|website|database)\b/i,
];

// Secrets and PII. Order matters: more specific patterns first.
const REDACTIONS = [
  { label: 'JWT', re: /\beyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\b/g },
  { label: 'API_KEY', re: /\bAIza[0-9A-Za-z_-]{30,}\b/g },
  { label: 'API_KEY', re: /\b(?:sk|pk|rk)-[A-Za-z0-9_-]{16,}\b/g },
  { label: 'API_KEY', re: /\bAKIA[0-9A-Z]{16}\b/g },
  { label: 'SECRET', re: /\b(?:password|passwd|pwd|secret|token|api[_-]?key)\s*[:=]\s*\S+/gi },
  { label: 'SECRET', re: /\bBearer\s+[A-Za-z0-9._~+/=-]{16,}/gi },
  { label: 'DB_URL', re: /\b(?:postgres(?:ql)?|mysql|mongodb(?:\+srv)?|redis):\/\/\S+/gi },
  { label: 'EMAIL', re: /\b[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}\b/g },
  { label: 'CARD', re: /\b(?:\d[ -]?){13,19}\b/g },
  { label: 'COORDS', re: /-?\d{1,3}\.\d{3,}\s*[,;]\s*-?\d{1,3}\.\d{3,}/g },
  { label: 'PHONE', re: /(?:\+?\d[\d\s().-]{6,}\d)/g },
  { label: 'TOKEN', re: /\b[A-Za-z0-9_-]{40,}\b/g },
];

module.exports = { INJECTION_PATTERNS, OFF_SCOPE_PATTERNS, HARMFUL_PATTERNS, REDACTIONS };
