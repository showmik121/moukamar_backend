/*
 * frontend-এর data.js আর bd-locations.js থেকে seed SQL বানায়।
 * হাতে ৬৪ জেলা + শত শত উপজেলা + ১২টা রোগের ধাপ লিখতে গেলে ভুল হবেই,
 * তাই আসল ডাটা থেকেই তৈরি করা হচ্ছে।
 *
 * চালানো:  node sql/gen_seed.js <frontend/js ফোল্ডার> sql/10_seed.sql
 *
 * ১৫ টেবিলের নকশায় যা বদলেছে:
 *   • months, bee_species, crops টেবিল নেই — মাসের নাম ভিউ/ইভেন্টে
 *     ELT() দিয়ে আসে, প্রজাতি আর ফসল সাধারণ লেখা (hives.species,
 *     spray_alerts.crop, users.main_crop)। তাই এগুলোর seed নেই।
 *   • symptoms আর disease_symptoms নেই — লক্ষণ এখন disease_steps-এর
 *     সারি (kind = 'symptom'), লেখা = লক্ষণের নাম, ক্রম = SYMPTOMS
 *     তালিকার ক্রম (আগের s1, s2 … কোডের ক্রম)।
 *   • flora_blooms নেই — ফুলের মাসের তালিকা থেকে flora.bloom_from আর
 *     bloom_to বের করা হয় (১২, ১, ২ → ১২ থেকে ২)।
 *
 * ফাইলগুলো vm.runInNewContext-এ চালানো হয় — ওই context-এ require,
 * process বা fs নেই, তাই শুধু ডাটা বের হয়, আর কিছু করতে পারে না।
 */
const fs = require('fs');
const path = require('path');
const vm = require('vm');

const [jsDir, outFile] = process.argv.slice(2);
if (!jsDir || !outFile) {
  console.error('ব্যবহার: node gen_seed.js <js ফোল্ডার> <আউটপুট.sql>');
  process.exit(1);
}

const sandbox = { window: {}, console: { log() {}, warn() {}, error() {} } };
const context = vm.createContext(sandbox);

for (const file of ['bd-locations.js', 'data.js']) {
  const code = fs.readFileSync(path.join(jsDir, file), 'utf8');
  vm.runInContext(code, context, { filename: file, timeout: 5000 });
}

// `const X = ...` vm context-এ lexical binding হয়, sandbox object-এর property হয় না।
// তাই একই context-এর ভেতরে একটা expression চালিয়ে মানগুলো বের করতে হয়।
const { BD_LOCATIONS, DISTRICT_CENTERS, SYMPTOMS, DISEASES, FLORA } =
  vm.runInContext(
    '({ BD_LOCATIONS, DISTRICT_CENTERS, SYMPTOMS, DISEASES, FLORA })',
    context
  );

// ---- সহায়ক ----
const q = (v) => (v === null || v === undefined ? 'NULL' : `'${String(v).replace(/'/g, "''")}'`);
const n = (v) => (v === null || v === undefined || v === '' ? 'NULL' : Number(v));
const out = [];
const say = (line = '') => out.push(line);

// রোগের লক্ষণগুলো SYMPTOMS তালিকার ক্রমে সাজানো (আগের কোড s1 < s2 < … < s10)।
// data.js-এ রোগের symptoms-এ লক্ষণের চাবি থাকে (আগে কোড, এখন লেখা) —
// দুই রকমই চলে, কারণ লেখাটা সবসময় SYMPTOMS[চাবি]।
const symptomKeys = Object.keys(SYMPTOMS);
const symptomRank = (key) => {
  const i = symptomKeys.indexOf(key);
  if (i < 0) throw new Error(`অচেনা লক্ষণ: ${key}`);
  return i;
};
const symptomTexts = (d) =>
  [...(d.symptoms || [])].sort((a, b) => symptomRank(a) - symptomRank(b)).map((k) => SYMPTOMS[k]);

// ফুলের মাসের তালিকা → (bloom_from, bloom_to)। তালিকাটা একটানা হতে হবে,
// বছর পেরোলেও চলে: [12, 1, 2] → (12, 2)।
function bloomRange(f) {
  const months = f.months || [];
  if (!months.length) {
    const from = f.bloom_from ?? f.from;
    const to = f.bloom_to ?? f.to;
    if (from && to) return [Number(from), Number(to)];
    throw new Error(`${f.name}: ফোটার মাস নেই`);
  }
  const set = new Set(months.map(Number));
  for (const m of set) {
    if (!(m >= 1 && m <= 12)) throw new Error(`${f.name}: ভুল মাস ${m}`);
  }
  if (set.size === 12) return [1, 12];
  const prev = (m) => (m === 1 ? 12 : m - 1);
  const next = (m) => (m === 12 ? 1 : m + 1);
  const starts = [...set].filter((m) => !set.has(prev(m)));
  const ends = [...set].filter((m) => !set.has(next(m)));
  if (starts.length !== 1 || ends.length !== 1) {
    throw new Error(`${f.name}: মাসগুলো একটানা নয় (${months.join(', ')})`);
  }
  return [starts[0], ends[0]];
}

say('-- =====================================================================');
say('-- ১০ — seed ডাটা (জেলা, উপজেলা, রোগ, ফুল)');
say('-- এই ফাইলটা হাতে লেখা নয় — frontend-এর data.js ও bd-locations.js থেকে');
say('-- sql/gen_seed.js দিয়ে তৈরি। ডাটা বদলালে আবার তৈরি করতে হবে।');
say('--');
say('-- নতুন (খালি) ডাটাবেজে সব migration-এর পরে একবার চলে');
say('-- (deploy/bootstrap.py seed-reference, diseases খালি থাকলে)।');
say('--');
say('-- চালান:  .\\db.ps1 -File sql\\10_seed.sql');
say('-- =====================================================================');
say('');
say('SET NAMES utf8mb4;');
say('START TRANSACTION;');
say('');

// ---- জেলা ----
const districts = Object.keys(BD_LOCATIONS);
say(`-- ১. জেলা — ${districts.length}টি, স্থানাঙ্ক DISTRICT_CENTERS থেকে`);
say('INSERT INTO districts (name, lat, lng) VALUES');
say(districts.map((d) => {
  const c = (DISTRICT_CENTERS && DISTRICT_CENTERS[d]) || [null, null];
  return `  (${q(d)}, ${n(c[0])}, ${n(c[1])})`;
}).join(',\n'));
say('ON DUPLICATE KEY UPDATE lat = VALUES(lat), lng = VALUES(lng);');
say('');

// ---- উপজেলা ----
const upazilaRows = [];
for (const d of districts) {
  for (const u of BD_LOCATIONS[d]) {
    upazilaRows.push(`  ((SELECT id FROM districts WHERE name = ${q(d)}), ${q(u)})`);
  }
}
say(`-- ২. উপজেলা — ${upazilaRows.length}টি (জেলার সাথে 1:M)`);
say('INSERT INTO upazilas (district_id, name) VALUES');
say(upazilaRows.join(',\n'));
say('ON DUPLICATE KEY UPDATE name = VALUES(name);');
say('');

// ---- মৌমাছির প্রজাতি ও ফসল — টেবিল নেই ----
say('-- মৌমাছির প্রজাতি (hives.species) আর ফসল (spray_alerts.crop,');
say('-- users.main_crop) এখন সাধারণ লেখা — আলাদা টেবিল নেই, তাই এখানে');
say('-- ঢোকানোর কিছু নেই। আগের তালিকা ছিল:');
say('--   প্রজাতি: Apis mellifera, Apis cerana, Apis dorsata, Apis florea');
say('--   ফসল:    সরিষা, ধান, গম, ভুট্টা, আলু, লিচু, আম, সবজি, তিল, কালোজিরা, ধনিয়া');
say('');

// ---- রোগ ----
say(`-- ৩. রোগ ও শত্রু — ${DISEASES.length}টি`);
say('INSERT INTO diseases (code, name, kind, risk, cause, spread) VALUES');
say(DISEASES.map((d) =>
  `  (${q(d.id)}, ${q(d.name)}, ${q(d.kind)}, ${q(d.risk)}, '', '')`).join(',\n'));
say('ON DUPLICATE KEY UPDATE name = VALUES(name), kind = VALUES(kind), risk = VALUES(risk);');
say('');

// ---- রোগের ধাপ (লক্ষণসহ) ----
const stepRows = [];
let symptomRowCount = 0;
for (const d of DISEASES) {
  const lists = [
    ['symptom', symptomTexts(d)],
    ['sign', d.signs || []],
    ['prevent', d.prevent || []],
    ['treat', d.treat || []],
  ];
  for (const [kind, texts] of lists) {
    texts.forEach((text, i) => {
      stepRows.push(`  ((SELECT id FROM diseases WHERE code = ${q(d.id)}),` +
                    ` ${q(kind)}, ${i + 1}, ${q(text)})`);
      if (kind === 'symptom') symptomRowCount += 1;
    });
  }
}
say(`-- ৪. রোগের ধাপ — ${stepRows.length}টি (এর মধ্যে লক্ষণ ${symptomRowCount}টি)`);
say("--    kind = 'symptom' → ছোট লক্ষণের নাম (আগে symptoms + disease_symptoms");
say('--                       টেবিলে ছিল); এক লক্ষণ কয়েক রোগে থাকলে লেখা হুবহু এক');
say("--    kind = 'sign' / 'prevent' / 'treat' → লক্ষণের বর্ণনা, প্রতিরোধ, চিকিৎসা");
say('INSERT INTO disease_steps (disease_id, kind, step_no, text) VALUES');
say(stepRows.join(',\n'));
say('ON DUPLICATE KEY UPDATE text = VALUES(text);');
say('');

// ---- ফুল ----
say(`-- ৫. ফুল — ${FLORA.length}টি, কোন মাস থেকে কোন মাস ফোটে সহ`);
say('--    from > to হলে বছর পেরিয়ে যায় (১২ → ২ = ডিসেম্বর, জানুয়ারি, ফেব্রুয়ারি)');
say('INSERT INTO flora (name, where_found, is_dearth, bloom_from, bloom_to) VALUES');
say(FLORA.map((f) => {
  const [from, to] = bloomRange(f);
  return `  (${q(f.name)}, ${q(f.where)}, ${f.dearth ? 1 : 0}, ${from}, ${to})`;
}).join(',\n'));
say('ON DUPLICATE KEY UPDATE where_found = VALUES(where_found), is_dearth = VALUES(is_dearth),');
say('                        bloom_from = VALUES(bloom_from), bloom_to = VALUES(bloom_to);');
say('');

say('COMMIT;');
say('');
say('-- ---- যাচাই ----');
say("SELECT 'districts' AS টেবিল, COUNT(*) AS সারি FROM districts");
say("UNION ALL SELECT 'upazilas', COUNT(*) FROM upazilas");
say("UNION ALL SELECT 'diseases', COUNT(*) FROM diseases");
say("UNION ALL SELECT 'disease_steps', COUNT(*) FROM disease_steps");
say("UNION ALL SELECT 'disease_steps (লক্ষণ)', COUNT(*) FROM disease_steps WHERE kind = 'symptom'");
say("UNION ALL SELECT 'flora', COUNT(*) FROM flora;");

fs.writeFileSync(outFile, out.join('\n') + '\n', 'utf8');
console.log('districts=%d upazilas=%d diseases=%d steps=%d (symptom=%d) flora=%d',
  districts.length, upazilaRows.length, DISEASES.length,
  stepRows.length, symptomRowCount, FLORA.length);
console.log('লেখা হয়েছে: ' + outFile);
