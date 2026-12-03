const { GoogleGenAI, HarmCategory, HarmBlockThreshold } = require('@google/genai');
const env = require('../config/env');

/**
 * The ONLY module that talks to the LLM provider. Callers must go through
 * src/guardrails (guardedGenerate). To switch provider later, replace this file
 * while keeping the generateText() contract.
 */

class LlmError extends Error {
  constructor(code, message) {
    super(message || code);
    this.name = 'LlmError';
    // code: not_configured | rate_limited | timeout | blocked | empty | unavailable
    this.code = code;
  }
}

const SAFETY_SETTINGS = [
  { category: HarmCategory.HARM_CATEGORY_HARASSMENT, threshold: HarmBlockThreshold.BLOCK_MEDIUM_AND_ABOVE },
  { category: HarmCategory.HARM_CATEGORY_HATE_SPEECH, threshold: HarmBlockThreshold.BLOCK_MEDIUM_AND_ABOVE },
  { category: HarmCategory.HARM_CATEGORY_SEXUALLY_EXPLICIT, threshold: HarmBlockThreshold.BLOCK_MEDIUM_AND_ABOVE },
  // First-aid content mentions injuries/medication; only block clearly dangerous output.
  { category: HarmCategory.HARM_CATEGORY_DANGEROUS_CONTENT, threshold: HarmBlockThreshold.BLOCK_ONLY_HIGH },
];

const defaultSleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

let sdkClient = null;
let breakerOpenUntil = 0;

function getSdk() {
  if (!env.geminiApiKey) throw new LlmError('not_configured', 'GEMINI_API_KEY is not set');
  if (!sdkClient) sdkClient = new GoogleGenAI({ apiKey: env.geminiApiKey });
  return sdkClient;
}

function isRetryable(err) {
  const status = err && err.status;
  return status === 429 || status === 500 || status === 502 || status === 503 || status === 504 ||
    err?.name === 'AbortError' || err?.code === 'ETIMEDOUT' || err?.code === 'ECONNRESET';
}

function toLlmError(err) {
  if (err instanceof LlmError) return err;
  if (err?.status === 429) return new LlmError('rate_limited', 'Gemini rate limit reached');
  if (err?.name === 'AbortError') return new LlmError('timeout', 'Gemini request timed out');
  return new LlmError('unavailable', `Gemini request failed (${err?.status || err?.code || 'error'})`);
}

/**
 * @param {{systemInstruction:string, prompt:string}} input
 * @param {{sdk?:object, sleep?:function, maxRetries?:number, timeoutMs?:number, now?:function}} [deps] test hooks
 * @returns {Promise<{text:string, finishReason:string|undefined}>}
 */
async function generateText({ systemInstruction, prompt }, deps = {}) {
  const sleep = deps.sleep || defaultSleep;
  const now = deps.now || Date.now;
  const maxRetries = deps.maxRetries ?? env.geminiMaxRetries;
  const timeoutMs = deps.timeoutMs ?? env.geminiTimeoutMs;
  const sdk = deps.sdk || getSdk();

  if (now() < breakerOpenUntil) {
    throw new LlmError('rate_limited', 'Gemini quota cooling down');
  }

  let lastErr;
  for (let attempt = 0; attempt <= maxRetries; attempt += 1) {
    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), timeoutMs);
    try {
      const response = await sdk.models.generateContent({
        model: env.geminiModel,
        contents: prompt,
        config: {
          systemInstruction,
          safetySettings: SAFETY_SETTINGS,
          temperature: 0.3,
          maxOutputTokens: 800,
          abortSignal: controller.signal,
        },
      });
      clearTimeout(timer);

      const blockReason = response?.promptFeedback?.blockReason;
      if (blockReason) throw new LlmError('blocked', `Prompt blocked: ${blockReason}`);
      const candidate = response?.candidates?.[0];
      const finishReason = candidate?.finishReason;
      if (finishReason && !['STOP', 'MAX_TOKENS'].includes(String(finishReason))) {
        throw new LlmError('blocked', `Response blocked: ${finishReason}`);
      }
      const text = (response?.text || '').trim();
      if (!text) throw new LlmError('empty', 'Empty Gemini response');
      return { text, finishReason };
    } catch (err) {
      clearTimeout(timer);
      lastErr = err;
      if (err instanceof LlmError || !isRetryable(err) || attempt === maxRetries) break;
      const backoff = Math.min(8000, 500 * 2 ** attempt) + Math.floor(Math.random() * 250);
      await sleep(backoff);
    }
  }

  const llmErr = toLlmError(lastErr);
  if (llmErr.code === 'rate_limited') breakerOpenUntil = now() + 60_000;
  throw llmErr;
}

function resetBreakerForTests() {
  breakerOpenUntil = 0;
}

module.exports = { generateText, LlmError, SAFETY_SETTINGS, resetBreakerForTests };
