'use strict';
/**
 * AI Construction Assistant.
 * - Real mode: calls any OpenAI-compatible chat-completions endpoint (Azure OpenAI / OpenAI)
 *   using the key from the server .env. The key never reaches the app.
 * - Demo mode: a built-in rule-based estimator (clearly labelled "Demo mode").
 */
const config = require('../config');

const SYSTEM_PROMPT = `You are the Smart Serve AI Construction Assistant for homeowners and service providers in Pakistan.
Answer questions about home construction, renovation, cement, bricks, sand, steel, paint, tiles, plumbing,
electrical work, roofing, kitchen and bathroom renovation, interior design, home maintenance, material estimates and costs.
Show the calculation steps and assumptions, use feet / square feet and PKR, add ~5-10% wastage where relevant,
and remind users that prices vary by city and market and that a professional should confirm structural work.
Politely decline topics unrelated to homes and construction. Keep answers concise and well structured.`;

function aiConfigured() {
  return Boolean(config.ai.url && config.ai.key);
}

async function askReal(messages) {
  const headers = { 'Content-Type': 'application/json' };
  if (config.ai.provider === 'azure') headers['api-key'] = config.ai.key;
  else headers.Authorization = `Bearer ${config.ai.key}`;
  const body = {
    messages: [{ role: 'system', content: SYSTEM_PROMPT }, ...messages],
    temperature: 0.3,
    max_tokens: 800,
  };
  if (config.ai.model) body.model = config.ai.model;
  const ctrl = new AbortController();
  const timer = setTimeout(() => ctrl.abort(), 45000);
  try {
    const res = await fetch(config.ai.url, { method: 'POST', headers, body: JSON.stringify(body), signal: ctrl.signal });
    if (!res.ok) {
      const t = await res.text();
      console.error('[ai] provider error', res.status, t.slice(0, 300));
      throw Object.assign(new Error('The AI service is not available right now. Please try again.'), { status: 502 });
    }
    const json = await res.json();
        const text = json.choices?.[0]?.message?.content?.trim() || 'No answer was returned.';
    return text
      .replace(/\*\*(.+?)\*\*/g, '$1')   // **bold** -> bold
      .replace(/^#{1,6}\s*/gm, '')       // ## headings -> plain
      .replace(/^\s*[\*\-]\s+/gm, '• ')  // * list -> • list
      .replace(/`/g, '');
  } finally {
    clearTimeout(timer);
  }
}

/* ------------------------- demo estimator ------------------------- */
function dims(text) {
  const m = text.match(/(\d+(?:\.\d+)?)\s*(?:ft|feet|')?\s*(?:x|×|by|\*)\s*(\d+(?:\.\d+)?)/i);
  return m ? [Number(m[1]), Number(m[2])] : null;
}
const f = (n, d = 0) => Number(n).toLocaleString('en-PK', { maximumFractionDigits: d });

function demoAnswer(q) {
  const t = q.toLowerCase();
  const d = dims(t);
  const header = '🧪 Demo mode (built-in estimator — connect an AI API on the server for full answers)\n\n';

  if (/tile/.test(t)) {
    const [l, w] = d || [8, 6];
    const area = l * w;
    const tileArea = /12\s*x\s*12|1\s*x\s*1/.test(t) ? 1 : /16\s*x\s*16/.test(t) ? 1.78 : /2\s*x\s*4|24\s*x\s*48/.test(t) ? 8 : 4;
    const tiles = Math.ceil((area / tileArea) * 1.1);
    return `${header}Tile estimate for a ${l} ft × ${w} ft floor:\n• Floor area = ${f(area)} sq ft\n• Tile size assumed = ${tileArea} sq ft per tile${tileArea === 4 ? ' (2×2 ft)' : ''}\n• Tiles = ${f(area)} ÷ ${tileArea} + 10% wastage ≈ ${tiles} tiles\n• Tile adhesive/cement: about ${Math.ceil(area / 40)} bags (1 bag ≈ 40 sq ft)\n• Grout: about ${Math.max(1, Math.ceil(area / 100))} kg\n\nFor bathroom walls, add wall area: perimeter × height (e.g. 2×(${l}+${w}) × 7 ft = ${f(2 * (l + w) * 7)} sq ft) minus door area.`;
  }
  if (/brick/.test(t) || /boundary wall/.test(t)) {
    const [l, h] = d || [100, 7];
    const area = l * h;
    const bricks9 = Math.ceil(area * 13.5 * 1.05);
    const bricks45 = Math.ceil(area * 6.5 * 1.05);
    return `${header}Brick estimate for a wall ${l} ft long × ${h} ft high (${f(area)} sq ft):\n• 9-inch wall: ≈ 13.5 bricks/sq ft → about ${f(bricks9)} bricks (5% wastage)\n• 4.5-inch wall: ≈ 6.5 bricks/sq ft → about ${f(bricks45)} bricks\n• Mortar 1:6 for a 9-inch wall: roughly ${Math.ceil(area * 0.075)} bags of cement and ${Math.ceil(area * 0.45)} cft of sand\n\nA boundary wall also needs: excavation, a brick or concrete foundation, a DPC layer, columns every 10–12 ft, plaster (1:4) and paint. Ask a mason to check soil and height limits.`;
  }
  if (/paint/.test(t)) {
    const [l, w] = d || [12, 10];
    const wall = 2 * (l + w) * 10;
    const ceiling = l * w;
    const total = wall + ceiling;
    return `${header}Paint estimate for a ${l} × ${w} ft room (10 ft height):\n• Walls = 2×(${l}+${w})×10 = ${f(wall)} sq ft, ceiling = ${f(ceiling)} sq ft\n• Total ≈ ${f(total)} sq ft (subtract doors/windows ~ 40 sq ft each)\n• Emulsion covers ~350 sq ft per gallon per coat → 2 coats ≈ ${Math.ceil((total * 2) / 350)} gallons\n• Primer: about ${Math.ceil(total / 400)} gallon(s); wall putty: about ${Math.ceil(total / 100)} kg`;
  }
  if (/cement|concrete|floor|slab|room|plaster/.test(t)) {
    const [l, w] = d || [10, 12];
    const area = l * w;
    const wet = area * 0.25; // 3-inch floor
    const dry = wet * 1.54;
    const cementBags = Math.ceil((dry / 7) / 1.25);
    const sand = Math.ceil((dry * 2) / 7);
    const crush = Math.ceil((dry * 4) / 7);
    const plasterArea = 2 * (l + w) * 10;
    const plasterBags = Math.ceil(plasterArea / 90);
    return `${header}Cement estimate for a ${l} × ${w} ft room (${f(area)} sq ft):\n\n1) 3-inch floor concrete (1:2:4)\n• Wet volume = ${f(area)} × 0.25 ft = ${f(wet, 1)} cft → dry volume ×1.54 = ${f(dry, 1)} cft\n• Cement = ${f(dry, 1)} ÷ 7 ÷ 1.25 cft/bag ≈ ${cementBags} bags (50 kg)\n• Sand ≈ ${sand} cft, crush ≈ ${crush} cft\n\n2) Wall plaster ½-inch (1:4), 10 ft height\n• Plaster area ≈ ${f(plasterArea)} sq ft → about ${plasterBags} bags of cement\n\nTotal ≈ ${cementBags + plasterBags} bags. Add 5% wastage.`;
  }
  if (/steel|sariya|rebar/.test(t)) {
    const [l, w] = d || [20, 20];
    const area = l * w;
    return `${header}Rule of thumb for an RCC roof slab of ${f(area)} sq ft: about 3.5–4.5 kg steel per sq ft → ${f(area * 3.5)}–${f(area * 4.5)} kg. Beams and columns are extra. A structural engineer must design the actual bar sizes and spacing.`;
  }
  if (/kitchen/.test(t)) {
    return `${header}Approximate kitchen renovation cost in Pakistan (2026, varies by city):\n• Basic (laminate cabinets, local granite, basic fittings): PKR 300,000 – 600,000\n• Mid-range (UV/acrylic cabinets, quartz/granite, branded fittings): PKR 600,000 – 1,500,000\n• Premium (imported hardware, built-in appliances): PKR 1,500,000+\nMain cost drivers: cabinet material, countertop, plumbing/electrical changes, tiles, hood and hob. Get 2–3 quotes from Smart Serve providers.`;
  }
  if (/bathroom/.test(t)) {
    return `${header}Approximate bathroom renovation cost (2026, varies by city): basic PKR 150,000–350,000; mid-range PKR 350,000–800,000; premium PKR 800,000+. Biggest items: tiles, sanitary ware, mixer/shower set, waterproofing and plumbing. Always waterproof the floor and 1 ft up the walls before tiling.`;
  }
  return `${header}I can estimate materials in demo mode. Try for example:\n• How much cement is needed for a 10x12 room?\n• How many tiles are needed for an 8x6 bathroom?\n• How many bricks for a 100x7 boundary wall?\n• How much paint for a 12x10 room?\n• What is the estimated cost of kitchen renovation?`;
}

async function ask(messages) {
  const clean = (messages || [])
    .filter((m) => m && ['user', 'assistant'].includes(m.role) && typeof m.content === 'string')
    .slice(-12)
    .map((m) => ({ role: m.role, content: m.content.slice(0, 2000) }));
  if (!clean.length || clean[clean.length - 1].role !== 'user') {
    throw Object.assign(new Error('Please type a question'), { status: 400 });
  }
  if (aiConfigured()) return { answer: await askReal(clean), demo: false };
  return { answer: demoAnswer(clean[clean.length - 1].content), demo: true };
}

module.exports = { ask, demoAnswer, aiConfigured };
