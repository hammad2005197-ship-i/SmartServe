'use strict';
/**
 * Server-side chat moderation.
 * Blocks phone numbers, emails, WhatsApp / social-media handles and external links,
 * including common bypass attempts (spaces, dashes, dots, "at"/"dot" words,
 * spelled-out digits, letter O instead of zero), while allowing normal
 * service talk such as prices, sizes, times and order numbers.
 */

const DIGIT_WORDS = {
  zero: '0', sifar: '0', oh: '0', one: '1', ek: '1', two: '2', do: '2', three: '3', teen: '3',
  four: '4', char: '4', chaar: '4', five: '5', panch: '5', paanch: '5', six: '6', chay: '6', chhe: '6',
  seven: '7', saat: '7', eight: '8', aath: '8', nine: '9', nau: '9', no: null,
};

const SOCIAL_KEYWORDS = [
  'whatsapp', 'watsapp', 'whatsap', 'watsap', 'wtsapp', 'whtsapp', 'wapp',
  'instagram', 'insta', 'facebook', 'tiktok', 'snapchat', 'telegram', 'twitter',
  'linkedin', 'imo', 'signal', 'viber', 'messenger', 'skype', 'discord', 'threads',
];
// keywords long/unique enough to search in the "squashed" (no spaces) text
const SQUASHED_KEYWORDS = ['whatsapp', 'watsapp', 'whatsap', 'instagram', 'facebook', 'tiktok', 'snapchat', 'telegram'];
const SHORT_SOCIAL = ['ig', 'fb', 'snap', 'wa', 'tg', 'insta'];
const CONTACT_INTENT = /\b(me|my|id|number|num|no|nmbr|account|acc|handle|profile|user ?name|username|is|par|pe|py|per|add|follow|dm|msg|message|contact|call|text|ping|link)\b/;

const LINK_PATTERNS = [
  { re: /\bwa\.me\b/i, reason: 'whatsapp_link' },
  { re: /\bchat\.whatsapp\.com\b/i, reason: 'whatsapp_link' },
  { re: /\b(instagram\.com|instagr\.am)\b/i, reason: 'instagram_link' },
  { re: /\b(facebook\.com|fb\.com|fb\.me|m\.me)\b/i, reason: 'facebook_link' },
  { re: /\b(tiktok\.com|vm\.tiktok)\b/i, reason: 'tiktok_link' },
  { re: /\b(snapchat\.com)\b/i, reason: 'snapchat_link' },
  { re: /\b(t\.me|telegram\.me)\b/i, reason: 'telegram_link' },
  { re: /\b(twitter\.com|x\.com|linkedin\.com|youtube\.com|youtu\.be)\b/i, reason: 'social_link' },
  { re: /\bhttps?:\/\/\S+/i, reason: 'external_link' },
  { re: /\bwww\.\S+/i, reason: 'external_link' },
  { re: /\b[a-z0-9-]{2,}\s*\.\s*(com|net|org|pk|me|io|ly|co|info|biz|link|site|online|app)\b/i, reason: 'external_link' },
];

function normalizeObfuscation(text) {
  let t = ' ' + text.toLowerCase() + ' ';
  // email obfuscation: "name at gmail dot com", "name(at)gmail[dot]com"
  t = t.replace(/\s*[\[\(\{<]\s*(at|@)\s*[\]\)\}>]\s*/g, '@');
  t = t.replace(/\s*[\[\(\{<]\s*(dot|\.)\s*[\]\)\}>]\s*/g, '.');
  t = t.replace(/\s+at\s+(?=[a-z0-9-]+\s*(\.|dot)\s*[a-z]{2,})/g, '@');
  t = t.replace(/\s+dot\s+(?=(com|net|org|pk|me|io|co)\b)/g, '.');
  return t;
}

/** Turns "zero three zero zero ..." into digits (only when 7+ digit words appear in a row). */
function spelledDigitsToNumbers(text) {
  const words = text.split(/[\s,.\-_/]+/);
  const toDigit = (w) => (/^\d$/.test(w) ? w : (DIGIT_WORDS[w] || null));
  const out = [];
  let run = [];
  const flush = () => {
    if (run.length >= 7) out.push(run.map(toDigit).join(''));
    else out.push(...run);
    run = [];
  };
  for (const w of words) {
    if (toDigit(w) !== null) run.push(w);
    else { flush(); out.push(w); }
  }
  flush();
  return out.join(' ');
}

/** Converts O/o -> 0 and l/I -> 1 inside tokens that are mostly digits ("O3OO1234567"). */
function fixLookalikeDigits(text) {
  return text.replace(/[0-9oOlI|]{7,}/g, (tok) => {
    const digits = (tok.match(/\d/g) || []).length;
    if (digits / tok.length < 0.5) return tok;
    return tok.replace(/[oO]/g, '0').replace(/[lI|]/g, '1');
  });
}

function isPhoneLike(d) {
  if (/^(\+|00)?92?3\d{9}$/.test(d)) return true;    // 03XXXXXXXXX / 923XXXXXXXXX
  if (/^(0092|92)3\d{9}$/.test(d)) return true;
  if (/^03\d{9}$/.test(d)) return true;
  if (/^3\d{9}$/.test(d)) return true;                 // 3001234567
  if (/^0\d{2,3}\d{6,8}$/.test(d) && d.length >= 10 && d.length <= 11) return true; // landline 042xxxxxxx
  if (/^(00|\+)?\d{11,15}$/.test(d)) return true;      // any other 11+ digit international number
  return false;
}

function findPhoneNumbers(text) {
  const hits = [];
  // digit groups separated by spaces / dashes / dots / brackets / slashes / underscores / stars / plus
  const re = /\+?\d[\d\s\-.()\/_*]{6,}\d/g;
  let m;
  while ((m = re.exec(text)) !== null) {
    const raw = m[0];
    const groups = raw.split(/[\s\-.()\/_*]+/).filter(Boolean);
    const digits = raw.replace(/[^\d+]/g, '').replace(/^\+/, '');
    if (digits.length < 10) continue;
    // a long run of many short numbers like "5000 5500 6000" is usually prices -> only block real phone shapes
    if (groups.length >= 3 && groups.every((g) => /^\d{3,5}$/.test(g)) && !/^(0|92|\+92|3)/.test(raw.trim())) continue;
    if (isPhoneLike(digits)) hits.push(raw.trim());
  }
  return hits;
}

function moderateMessage(input) {
  const reasons = new Set();
  if (!input || typeof input !== 'string') return { blocked: false, reasons: [] };
  const original = input.normalize('NFKC');

  let t = normalizeObfuscation(original);
  t = fixLookalikeDigits(t);
  const digitsView = spelledDigitsToNumbers(t); // used only for phone detection

  // 1. email
  if (/[a-z0-9._%+-]+\s*@\s*[a-z0-9-]+(\s*\.\s*[a-z]{2,})+/i.test(t)) reasons.add('email');

  // 2. phone numbers (incl. bypass formats)
  if (findPhoneNumbers(t).length || findPhoneNumbers(digitsView).length) reasons.add('phone');

  // 3. links
  for (const p of LINK_PATTERNS) if (p.re.test(t)) reasons.add(p.reason);

  // 4. @handles (but not emails, which are caught above)
  if (/(^|\s)@[a-z0-9._]{3,}/i.test(t)) reasons.add('social_handle');

  // 5. social platform keywords used to move the conversation off-platform
  const lower = t;
  const squashed = lower.replace(/[^a-z0-9]/g, '');
  const keywordHit = SOCIAL_KEYWORDS.find((k) => new RegExp(`\\b${k}\\b`).test(lower))
    || SQUASHED_KEYWORDS.find((k) => squashed.includes(k));
  if (keywordHit) reasons.add('social_platform');
  const shortHit = SHORT_SOCIAL.find((k) => new RegExp(`\\b${k}\\s*[:\\-=]?\\s*[@a-z0-9._]{3,}`).test(lower) && new RegExp(`\\b${k}\\b`).test(lower));
  if (shortHit && CONTACT_INTENT.test(lower)) reasons.add('social_handle');

  // 6. "username: xyz" / "id: xyz" style handles combined with a platform hint
  if (/\b(user ?name|handle|id)\s*[:=]\s*[a-z0-9._]{3,}/i.test(lower) && (keywordHit || shortHit)) reasons.add('social_handle');

  return { blocked: reasons.size > 0, reasons: [...reasons] };
}

module.exports = { moderateMessage, findPhoneNumbers, isPhoneLike };
