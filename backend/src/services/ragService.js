const env = require('../config/env');

/**
 * Simple, plain-language emergency self-help corpus grounded in
 * Red Cross, WHO, CDC, and Ready.gov public guidance for people waiting alone
 * until nearby helpers arrive.
 */
const KNOWLEDGE_CORPUS = [
  {
    slug: 'bleeding-control',
    category: 'health',
    title: 'If Someone Is Bleeding',
    content:
      '1) Press a clean cloth or bandage firmly on the wound with your palm.\n' +
      '2) Do not lift the cloth to check — if blood soaks through, put another clean cloth on top and keep pressing.\n' +
      '3) If there is no broken bone, gently raise the bleeding arm or leg higher than the heart and keep the person lying flat and calm.',
    keywords: ['bleeding', 'blood', 'cut', 'wound', 'injury', 'bandage', 'accident', 'trauma'],
    source_citation: 'Red Cross & WHO Basic First Aid',
  },
  {
    slug: 'fracture-immobilization',
    category: 'health',
    title: 'If a Leg, Arm, or Bone Looks Broken',
    content:
      '1) Do not try to straighten or push the bone back in, and do not move the injured person unless they are in immediate danger.\n' +
      '2) Keep the leg or arm completely still in the position you found it using a padded stick, trekking pole, or folded cardboard tied gently above and below the injury.\n' +
      '3) If you have a cold cloth, rest it gently on the swelling (never put ice directly on skin), stay warm, and keep checking that toes or fingers feel warm.',
    keywords: [
      'fracture',
      'fractured',
      'broken',
      'bone',
      'leg',
      'arm',
      'ankle',
      'knee',
      'fall',
      'sprain',
      'pain',
      'trek',
      'climb',
    ],
    source_citation: 'Red Cross & IFRC Trauma Guidelines',
  },
  {
    slug: 'burn-first-aid',
    category: 'health',
    title: 'If Someone Has a Burn',
    content:
      '1) Cool the burn right away under cool (not ice-cold) running water or a clean cool wet cloth for 10 to 20 minutes.\n' +
      '2) Cover it loosely with a clean non-stick cloth or clean plastic wrap.\n' +
      '3) Never put butter, oil, toothpaste, or ice on a burn, do not pop blisters, and do not pull off clothing stuck to the skin.',
    keywords: ['burn', 'fire', 'scald', 'blister', 'heat', 'skin'],
    source_citation: 'Red Cross Burn First Aid',
  },
  {
    slug: 'dehydration-ors',
    category: 'health',
    title: 'If Someone Is Weak, Dizzy, or Dehydrated',
    content:
      '1) Move to shade or a cool place and loosen tight clothes.\n' +
      '2) If fully awake and able to swallow, take small, slow sips of clean water or ORS (if no packet is available, mix 6 level teaspoons sugar + half a level teaspoon salt into 1 liter of clean boiled water).\n' +
      '3) Do not give tea, coffee, or soda — and if someone is confused, vomiting non-stop, or unconscious, do NOT give anything by mouth; lay them on their side.',
    keywords: ['dehydration', 'diarrhea', 'vomiting', 'ors', 'water', 'weakness', 'dizzy'],
    source_citation: 'WHO Oral Rehydration & Dehydration Guide',
  },
  {
    slug: 'hypoglycemia-insulin',
    category: 'health',
    title: 'If a Diabetic Person Feels Shaky or Needs Insulin Help',
    content:
      '1) If the person is awake but shaky, sweaty, or dizzy (low blood sugar), give quick sugar right away: 3 teaspoons of sugar in water, fruit juice, or glucose candy, and rest for 15 minutes.\n' +
      '2) If they are unconscious or cannot swallow safely, do not put food or water in their mouth — lay them gently on their side until medical help arrives.\n' +
      '3) Keep medicine names or prescriptions ready to share in the chatbox for helpers.',
    keywords: ['insulin', 'diabetes', 'sugar', 'hypoglycemia', 'fainting', 'medicine'],
    source_citation: 'IFRC Emergency Diabetes First Aid',
  },
  {
    slug: 'fever-heatstroke',
    category: 'health',
    title: 'If Someone Has High Fever or Heatstroke',
    content:
      '1) Move the person out of the sun into shade or a breezy room and loosen heavy clothing.\n' +
      '2) Wipe the body with cool damp cloths (especially neck, armpits, and forehead) and fan continuously.\n' +
      '3) Offer small sips of cool clean water only if they are fully alert.',
    keywords: ['fever', 'heatstroke', 'temperature', 'hot', 'chills', 'sunstroke', 'sick'],
    source_citation: 'WHO Heat Illness Field Guide',
  },
  {
    slug: 'breathing-chest',
    category: 'health',
    title: 'If Someone Is Struggling to Breathe',
    content:
      '1) Sit the person upright or leaning slightly forward — do not lay them flat if breathing feels harder.\n' +
      '2) Loosen tight collars, scarves, or belts and keep fresh air moving around them.\n' +
      '3) Help them take slow, calm breaths and avoid any walking or physical effort while waiting for help.',
    keywords: ['breathing', 'asthma', 'chest', 'oxygen', 'breathless', 'cough', 'choking'],
    source_citation: 'WHO Emergency Breathing Care',
  },
  {
    slug: 'safe-water-purification',
    category: 'food_water',
    title: 'How to Make Drinking Water Safe',
    content:
      '1) Never drink cloudy flood or stream water directly — filter it through a clean cloth first.\n' +
      '2) Boil the water at a rolling boil for at least 1 minute, then let it cool in a clean covered pot or bottle.\n' +
      '3) If you cannot boil water, use water purification tablets (or 8 drops of plain unscented household bleach per 1 gallon of clear water, mixed well and left for 30 minutes).',
    keywords: ['water', 'drinking', 'clean', 'boil', 'flood', 'contaminated', 'thirst', 'food'],
    source_citation: 'WHO & Ready.gov Safe Water Guide',
  },
  {
    slug: 'emergency-food-safety',
    category: 'food_water',
    title: 'Safe Food When Stranded or Power Is Out',
    content:
      '1) Throw away any open food, cardboard boxes, or flip-top packages that touched floodwater.\n' +
      '2) Sealed, undamaged metal cans are safe if you wash and clean the outside first; discard any bulging, leaking, or rusted cans.\n' +
      '3) Wash your hands with soap and clean water before eating, and eat small portions calmly to conserve supplies until helpers reach you.',
    keywords: ['food', 'hungry', 'ration', 'meal', 'canned', 'power', 'eat', 'kit'],
    source_citation: 'CDC & Ready.gov Emergency Food Safety',
  },
  {
    slug: 'flood-shelter-hypothermia',
    category: 'shelter',
    title: 'Staying Safe & Warm in Rain, Cold, or Floods',
    content:
      '1) Move to higher dry ground or an upper floor — never walk or drive through moving floodwater (even 6 inches of fast water can knock you down).\n' +
      '2) Avoid closed attics where rising water could trap you, and stay far away from fallen wires.\n' +
      '3) Take off wet clothes, wrap up in dry blankets, jackets, or tarps, and sit on a mat, bag, or dry wood instead of cold wet ground.',
    keywords: ['shelter', 'cold', 'rain', 'flood', 'hypothermia', 'wet', 'blanket', 'roof'],
    source_citation: 'Ready.gov & Sphere Shelter Standards',
  },
  {
    slug: 'rescue-signaling',
    category: 'rescue',
    title: 'What to Do While Stranded Alone Waiting for Rescue',
    content:
      '1) Stay in one safe, visible spot near your shared GPS pin unless immediate danger forces you to move.\n' +
      '2) Turn on phone battery-saver mode and send short text messages in the chatbox rather than long calls so your battery lasts.\n' +
      '3) Keep a bright cloth, phone flashlight, or whistle (3 short blows) ready to signal rescuers when they get close.',
    keywords: [
      'rescue',
      'stranded',
      'stuck',
      'trek',
      'hike',
      'trail',
      'mountain',
      'road',
      'transport',
      'ambulance',
      'vehicle',
    ],
    source_citation: 'Ready.gov & Aegis Field Protocol',
  },
  {
    slug: 'essential-supplies-kit',
    category: 'supplies',
    title: 'Using Basic Supplies & First-Aid Kits Safely',
    content:
      '1) Keep clean cloths, drinking water, a flashlight, and any needed medicines together in one dry bag.\n' +
      '2) Keep open cuts covered with clean gauze or cloth so dirt or dirty water cannot enter.\n' +
      '3) Write down exact items you still need (medicines, bandages, drinking water, dry food) in the chatbox so nearby helpers bring the right things.',
    keywords: ['kit', 'supplies', 'medical', 'first', 'aid', 'medicine', 'bandage', 'bag'],
    source_citation: 'Red Cross & Ready.gov Kit Checklist',
  },
];

function stemWord(word) {
  return String(word || '')
    .toLowerCase()
    .replace(/(ing|ied|ed|es|s)$/i, '');
}

function tokenize(text) {
  return String(text || '')
    .toLowerCase()
    .replace(/[^a-z0-9\s]/g, ' ')
    .split(/\s+/)
    .filter((w) => w.length >= 2);
}

function scoreDocument(doc, queryTokens, requestedCategory) {
  const rawDocTokens = [
    ...tokenize(doc.title),
    ...tokenize(doc.content),
    ...(Array.isArray(doc.keywords) ? doc.keywords.map((k) => k.toLowerCase()) : []),
  ];
  const docTokens = new Set(rawDocTokens);
  const docStems = new Set(rawDocTokens.map(stemWord));

  let overlap = 0;
  for (const token of queryTokens) {
    const stem = stemWord(token);
    if (docTokens.has(token) || (stem.length >= 3 && docStems.has(stem))) {
      overlap += 1;
    }
  }

  const keywordList = Array.isArray(doc.keywords)
    ? doc.keywords.map((k) => k.toLowerCase())
    : [];
  const keywordSet = new Set(keywordList);
  const keywordStems = new Set(keywordList.map(stemWord));

  let keywordBoost = 0;
  for (const token of queryTokens) {
    const stem = stemWord(token);
    if (keywordSet.has(token) || (stem.length >= 3 && keywordStems.has(stem))) {
      keywordBoost += 2.5;
    }
  }

  const categoryBoost = doc.category === requestedCategory ? 0.6 : 0;
  const norm = Math.sqrt(Math.max(1, queryTokens.length) * Math.max(1, docTokens.size));
  return (overlap + keywordBoost) / norm + categoryBoost * 0.25;
}

async function seedKnowledgeBase(pool) {
  for (const doc of KNOWLEDGE_CORPUS) {
    await pool.query(
      `INSERT INTO rag_knowledge_docs (slug, category, title, content, keywords, source_citation)
       VALUES ($1, $2, $3, $4, $5, $6)
       ON CONFLICT (slug) DO UPDATE SET
         category = EXCLUDED.category,
         title = EXCLUDED.title,
         content = EXCLUDED.content,
         keywords = EXCLUDED.keywords,
         source_citation = EXCLUDED.source_citation`,
      [doc.slug, doc.category, doc.title, doc.content, doc.keywords, doc.source_citation]
    );
  }
}

async function retrieveRelevantDocs(pool, { query, category = 'health', topK = 2 }) {
  let docs = [];
  try {
    const res = await pool.query('SELECT * FROM rag_knowledge_docs');
    docs = res.rows;
  } catch {
    docs = [];
  }

  if (!docs || docs.length === 0) {
    docs = KNOWLEDGE_CORPUS;
  }

  const queryTokens = tokenize(query);
  const ranked = docs
    .map((doc) => ({
      doc,
      score: scoreDocument(doc, queryTokens, category),
    }))
    .sort((a, b) => b.score - a.score)
    .slice(0, topK);

  return ranked;
}

function buildSimpleGuidanceText(docs) {
  const sections = docs
    .map((d, idx) => `${idx + 1}. ${d.title}\n${d.content}`)
    .join('\n\n');

  const sourcesLine = docs.map((d) => d.source_citation).join(' • ');

  return [
    'Nearby people have been alerted. Until help reaches you, stay calm and follow these simple steps:',
    '',
    sections,
    '',
    `Guidance source: ${sourcesLine}`,
  ].join('\n');
}

async function synthesizeWithGemini({ query, category, urgency, retrievedDocs }) {
  const contextText = retrievedDocs
    .map(
      (item, idx) =>
        `[${idx + 1}] ${item.doc.title} (${item.doc.source_citation}): ${item.doc.content}`
    )
    .join('\n');

  const prompt = `You are the Aegis community helper assistant. A person alone in a remote area needs ${category} help (urgency: ${urgency}) and helpers are on the way.
Situation: "${query}"

Using ONLY the verified guidance below, write simple, easy-to-read step-by-step instructions in plain text telling them what to do right now while waiting. Keep sentences short and calm.

Guidance:
${contextText}`;

  const url = `https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent?key=${encodeURIComponent(
    env.geminiApiKey
  )}`;
  const res = await fetch(url, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      contents: [{ parts: [{ text: prompt }] }],
    }),
  });
  if (!res.ok) {
    throw new Error(`Gemini API returned ${res.status}`);
  }
  const data = await res.json();
  const text = data?.candidates?.[0]?.content?.parts?.[0]?.text;
  if (!text) throw new Error('Empty Gemini response');
  return text.trim();
}

async function generateRagSuggestion({
  pool,
  query,
  category = 'health',
  urgency = 'high',
}) {
  const retrieved = await retrieveRelevantDocs(pool, { query, category, topK: 2 });
  const docs = retrieved.map((r) => r.doc);

  if (env.geminiApiKey && env.nodeEnv !== 'test') {
    try {
      const llmText = await synthesizeWithGemini({
        query,
        category,
        urgency,
        retrievedDocs: retrieved,
      });
      return {
        text: llmText,
        sources: docs.map((d) => ({ title: d.title, citation: d.source_citation })),
        generator: 'gemini_rag',
      };
    } catch (err) {
      console.warn('[Aegis RAG] Gemini unavailable, using simple RAG guide:', err.message);
    }
  }

  return {
    text: buildSimpleGuidanceText(docs),
    sources: docs.map((d) => ({ title: d.title, citation: d.source_citation })),
    generator: 'aegis_simple_rag',
  };
}

async function postRagSuggestionToChat({
  pool,
  io,
  requestId,
  authorUserId,
  query,
  category = 'health',
  urgency = 'high',
}) {
  const suggestion = await generateRagSuggestion({
    pool,
    query,
    category,
    urgency,
  });

  const insertRes = await pool.query(
    `INSERT INTO chat_messages (request_id, sender_id, message_text, message_type)
     VALUES ($1, $2, $3, 'rag_suggestion')
     RETURNING *`,
    [requestId, authorUserId, suggestion.text]
  );

  const fullMessage = {
    ...insertRes.rows[0],
    sender_name: 'Aegis Care Guide',
    sender_role: 'assistant',
  };

  if (io) {
    io.to(`request:${requestId}`).emit('chat_message', fullMessage);
  }

  return {
    message: fullMessage,
    sources: suggestion.sources,
    generator: suggestion.generator,
  };
}

module.exports = {
  KNOWLEDGE_CORPUS,
  seedKnowledgeBase,
  retrieveRelevantDocs,
  generateRagSuggestion,
  postRagSuggestionToChat,
};
