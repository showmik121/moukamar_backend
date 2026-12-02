# মৌখামার — ডাটাবেজ ডিজাইন (Normalized)

> frontend-এর প্রতিটা page-এর ফিচার ধরে ধরে বানানো। প্রতিটা টেবিলের পাশে
> লেখা আছে কোন page-এ এটা লাগে।

---

## ১. কেন নতুন করে সাজানো হলো — আগের schema-র সমস্যা

| আগে যা ছিল | কোন নিয়ম ভাঙছিল | এখন যা হলো |
|---|---|---|
| `diseases.signs` / `prevent` / `treat` — একটা TEXT কলামে JSON string | **1NF** (একটা ঘরে একাধিক মান) | `disease_steps` টেবিল — প্রতিটা লক্ষণ বা ধাপ আলাদা সারি (kind: symptom, sign, prevent, treat) |
| `flora.months` — `"[11,12,1]"` string | **1NF** | `flora.bloom_from`, `flora.bloom_to` — দুটো কলাম, প্রতিটায় একটাই মাস |
| `farms.flora` — একটাই ফুলের নাম, অথচ API-তে hardcoded list পাঠানো হচ্ছিল | **1NF** | কলামই নেই — খামারের ফুল তার মধু সংগ্রহ (`harvests.flora_id`) থেকে গোনা হয় |
| `inspections.disease_signs` — TEXT | **1NF** | `inspection_diseases` (M:N, severity সহ) |
| `users.district` + `upazila` — দুটোই string, প্রতি সারিতে বারবার; জেলার coordinate কোথাও নেই (এজন্যই `DISTRICT_COORDS` bug) | **3NF** (transitive dependency: জেলার তথ্য ব্যবহারকারীর উপর নির্ভর করে না) | `districts` (lat/lng সহ) → `upazilas` → সবাই শুধু `upazila_id` রাখে |
| `hives.queen`, `queen_age`, `queen_source`, `queen_color` | রানী বদলের **ইতিহাস** হারিয়ে যায় (অথচ `hive.html`-এ "রানী বদল" আছে) | `queens` টেবিল (1:M), চলতি রানী = `removed_on IS NULL` |
| `hives.last_inspection_days` — সংখ্যা হিসেব করে রাখা | **derived data**, একদিন পরেই ভুল | `v_hive_status` ভিউ, `DATEDIFF` দিয়ে সবসময় তাজা |
| `outbreaks` — `disease_name`, `where`, `farms_affected` হাতে লেখা | derived + 2NF | `v_area_outbreaks` ভিউ, `inspection_diseases` থেকে গোনা |
| কোনো পরিবর্তনের হিসাব রাখা হচ্ছিল না | — | trigger `hive_events`-এ `edit` / `delete` সারি লেখে |

---

## ২. কেন ৩০ থেকে ১৫ টেবিল

আগে ৩০টা টেবিল ছিল। অনেকগুলো ছিল ছোট lookup বা 1:1 টেবিল। প্রতিটা
টেবিল মানে আরেকটা model, আরেকটা JOIN, আরেকটা migration। প্রজেক্টের
আকারের তুলনায় এটা বেশি ছিল। তাই ১৫টা টেবিল সরানো হলো। ডাটা
হারায়নি — অন্য টেবিলের কলামে গেছে, কোডের তালিকায় গেছে, বা হিসাব
করে পাওয়া যায়।

**কোন টেবিল কোথায় গেল**

- `farmer_profiles` → `users`-এর চারটা কলাম: `farm_name`, `farm_type`,
  `experience_years`, `rating`।
- `cropper_profiles` → `users.main_crop`। ফসলের নাম, সাধারণ লেখা।
- `crops` → `spray_alerts.crop` আর `users.main_crop` এখন সাধারণ লেখা।
  form-এর ফসলের তালিকা কোডে আছে (`apps/reference/constants.py`)।
- `bee_species` → `hives.species` সাধারণ লেখা। প্রজাতির পরিচিতির
  তালিকাও কোডে constant।
- `months` → টেবিল নেই। বাংলা মাসের নাম SQL-এ `ELT(...)` দিয়ে আসে,
  কোডে একটা constant দিয়ে।
- `flora_blooms` → `flora.bloom_from` আর `flora.bloom_to` (মাস ১–১২)।
  `from` বড় হলে বছর ঘুরে যায়: ১২ → ২ মানে ডিসেম্বর থেকে ফেব্রুয়ারি।
  ভুল মাস আটকায় `chk_flora_bloom_range`।
- `symptoms` + `disease_symptoms` → `disease_steps`-এ নতুন kind
  `symptom`। একই লক্ষণ কয়েকটা রোগে থাকলে লেখাটা হুবহু এক।
- `farm_flora` → সরানো হলো। খামার বা খামারির ফুল এখন তার মধু
  সংগ্রহ (`harvests.flora_id`) থেকে গোনা হয়।
- `audit_log` → `hive_events`। audit trigger এখন `edit` আর `delete`
  kind-এর সারি লেখে। কে বদলাল, তা আগের মতো `@app_user_id` থেকে আসে
  (`apps/trust/middleware.py`)।
- `posts`, `comments`, `tags`, `post_tags`, `post_votes` → কমিউনিটি
  (ফোরাম) ফিচারটাই বাদ। সাথে upvote গণনার ২টা trigger-ও গেছে।

**কী ছাড়তে হলো (trade-off)**

- lookup টেবিলের জায়গায় লেখার কলাম। তাই ডাটাবেজ নিজে আর বানান
  মেলায় না — "সরিষা" আর "সরিসা" দুটোই ঢুকতে পারে। form-এর তালিকা এই
  ভুল কমায়, কিন্তু সরাসরি SQL দিলে আটকায় না।
- ফসল বা প্রজাতির তালিকা বদলাতে কোড বদলাতে হয়, শুধু একটা সারি নয়।
  এই তালিকা প্রায় বদলায় না, তাই এটা মেনে নেওয়া গেল।
- `months` ছিল ১২টা স্থির সারি। CHECK (১–১২) আর `ELT()` একই কাজ করে,
  JOIN ছাড়াই। স্থির ছোট তালিকার জন্য টেবিলের চেয়ে CHECK সহজ।
- `bloom_from` / `bloom_to` শুধু একটানা মাস ধরতে পারে। মাঝে ফাঁক
  থাকলে (যেমন জানুয়ারি আর মে, মাঝে কিছু না) লেখা যায় না। এখনকার
  সব ফুলের মাস একটানা, তাই কিছু হারায়নি।
- `users`-এ খামারি আর কৃষক দুজনের ঘর একসাথে। কৃষকের সারিতে খামারের
  ঘর ফাঁকা, খামারির সারিতে `main_crop` ফাঁকা। এটা পুরোপুরি normalized
  নয়, কিন্তু টেবিল আর JOIN কমে। ভূমিকা মাত্র তিনটা, তাই ফাঁকা ঘরও কম।
- লক্ষণের আর আলাদা কোড নেই, শুধু লেখা। একই লক্ষণ কয়েক রোগে থাকলে
  লেখাটা কয়েকবার জমা থাকে। লক্ষণ দিয়ে রোগ খুঁজতে লেখা মিলিয়ে খুঁজতে হয়।
- বাক্সের ইতিহাস আর বদলের হিসাব এখন এক টেবিলে। দুটো আলাদা করতে
  `kind` দেখতে হয়। বাক্স মুছলে `hive_events.hive_id` NULL হয়
  (ON DELETE SET NULL), কিন্তু সারিটা থাকে; note-এ বাক্সের কোড থাকে।
- খামারের ফুল আর হাতে বসানো হয় না। নতুন খামারে মধু না তুললে কোনো
  ফুল দেখায় না। তবে তালিকাটা আর পুরনো হয় না — আসল সংগ্রহ থেকে আসে।

---

## ৩. টেবিলের তালিকা (১৫টা)

### ক. এলাকা (lookup, 1:M শিকল)
| টেবিল | কলাম | কোথায় লাগে |
|---|---|---|
| `districts` | id, name(UQ), lat, lng | register, map, directory |
| `upazilas` | id, district_id→, name, UQ(district_id,name) | cascading dropdown |

### খ. মানুষ
| টেবিল | কলাম | কোথায় লাগে |
|---|---|---|
| `users` | id, phone(UQ), email(UQ), name, password, role, upazila_id→, is_active, is_staff, created_at, farm_name, farm_type, experience_years, rating, main_crop | login, register, profile, directory, alerts, admin |

### গ. খামার ও বাক্স
| টেবিল | কলাম | কোথায় লাগে |
|---|---|---|
| `farms` | id, owner_id→, name, upazila_id→, farm_type, status, established_on, lat, lng, created_at | hives, map, dashboard |
| `hives` | id, code(UQ), farm_id→, species (লেখা), frames, filled, state, installed_on | hives, hive, bees |
| `queens` | id, hive_id→, source, color_mark, installed_on, removed_on, note | hive — রানী বসানো/বদল |
| `hive_events` | id, hive_id→ (NULL চলে), event_date, kind, note, actor_id→ | hive — ইতিহাস, আর বদল-মোছার হিসাব |

`hive_events.kind`: inspect, harvest, queen, move, disease, other — আর
trigger-এর লেখা edit, delete।

### ঘ. পরিদর্শন ও রোগ
| টেবিল | কলাম | কোথায় লাগে |
|---|---|---|
| `inspections` | id, hive_id→, inspector_id→, inspect_date, frames_filled, state, queen_seen, eggs_seen, notes, UQ(hive_id,inspect_date) | inspections |
| `inspection_diseases` | inspection_id→, disease_id→, severity (M:N) | পাওয়া রোগ, outbreak |
| `diseases` | id, code(UQ), name, kind, risk, cause, spread | diseases |
| `disease_steps` | id, disease_id→, kind ('symptom'/'sign'/'prevent'/'treat'), step_no, text | **লক্ষণ দিয়ে রোগ খোঁজা**, ধাপে ধাপে চিকিৎসা |

### ঙ. মধু ও ফুল
| টেবিল | কলাম | কোথায় লাগে |
|---|---|---|
| `harvests` | id, hive_id→, harvester_id→, harvest_date, kg, moisture, flora_id→, notes | harvests, খামারের ফুল |
| `flora` | id, name(UQ), where_found, is_dearth, bloom_from, bloom_to | calendar |

### চ. সতর্কতা
| টেবিল | কলাম | কোথায় লাগে |
|---|---|---|
| `spray_alerts` | id, cropper_id→, upazila_id→, spray_date, spray_time, crop (লেখা), chemical, notes | alerts — কৃষকের form |
| `notifications` | id, recipient_id→, kind, title, body, ref_table, ref_id, unread, created_at | alerts, dashboard |

---

## ৪. ER ডায়াগ্রাম (মূল অংশ)

```mermaid
erDiagram
    districts ||--o{ upazilas : "আছে"
    upazilas  ||--o{ users    : "বাসিন্দা"
    upazilas  ||--o{ farms    : "অবস্থান"
    users     ||--o{ farms    : "মালিক"
    farms     ||--o{ hives    : "ধারণ করে"
    hives     ||--o{ queens   : "রানীর ইতিহাস"
    hives     |o--o{ hive_events : "ঘটনা ও বদল"
    users     |o--o{ hive_events : "কে করল"
    hives     ||--o{ inspections : "পরিদর্শন"
    hives     ||--o{ harvests    : "মধু"
    flora     |o--o{ harvests    : "উৎস"
    inspections }o--o{ diseases  : "inspection_diseases"
    diseases  ||--o{ disease_steps : "লক্ষণ/চিকিৎসা/প্রতিরোধ"
    users     ||--o{ spray_alerts  : "কৃষক দেয়"
    upazilas  ||--o{ spray_alerts  : "কোথায়"
    users     ||--o{ notifications : "পায়"
```

প্রতিটা কলাম আর ON DELETE নিয়ম [ERD.md](ERD.md)-এ।

---

## ৫. কোন MySQL topic কোন ফাইলে থাকবে

| ফাইল | কী থাকে | অবস্থা |
|---|---|---|
| `sql/01_create_database.sql` | CREATE DATABASE, utf8mb4, event scheduler চালু | ✅ |
| *Django migration* | ১৫টা টেবিল, PK, FK, UNIQUE, DEFAULT, index | ✅ |
| `sql/02_constraints.sql` | CHECK constraint (আর্দ্রতা ≤ ৩০%, ফ্রেম, কেজি, ফোনের format, ভূমিকা, অবস্থা, অবস্থান, ফুলের মাস ১–১২) | ✅ |
| `sql/03_indexes.sql` | FULLTEXT, covering ও composite index | ✅ |
| `sql/04_fk_actions.sql` | প্রতিটা FK-র ON DELETE নিয়ম (১১ CASCADE, ৬ SET NULL, ২ RESTRICT) — dynamic SQL দিয়ে | ✅ |
| `sql/05_views.sql` | ৮টা ভিউ (hive status, overdue, farm summary, farmer directory, monthly honey, outbreak, disease-symptom, dashboard) | ✅ |
| `sql/06_functions.sql` | ৮টা FUNCTION (বাংলা অঙ্ক, মধুর যোগফল, রানীর বয়স, স্বাস্থ্যের নম্বর, ফুল কম মাস) | ✅ |
| `sql/07_procedures.sql` | ৬টা PROCEDURE — transaction, SIGNAL, EXIT HANDLER, CURSOR, SAVEPOINT, OUT প্যারামিটার | ✅ |
| `sql/08_triggers.sql` | ১০টা TRIGGER — স্প্রে fan-out, রোগের সতর্কতা, যে যাচাই CHECK পারে না, রানী বসলে অবস্থা, আর ৪টা audit trigger (`hive_events`-এ লেখে) | ✅ |
| `sql/09_events.sql` | ৩টা EVENT — রাতের সতর্কতা, পুরনো notification মোছা, ফুল কম মৌসুমের খবর | ✅ |
| `sql/10_seed.sql` | ৬৪ জেলা, ৫০১ উপজেলা, ৮টা রোগ, রোগের লক্ষণ ও ধাপ, ফুল (ফোটার মাস সহ) — `data.js` থেকে তৈরি | ✅ |
| `sql/11_users_grants.sql` | ৩টা ROLE, ৩টা ব্যবহারকারী, GRANT/REVOKE, dynamic SQL দিয়ে টেবিল-ভিত্তিক অনুমতি | ✅ |
| `sql/legacy/` | পুরনো (৩০ টেবিলের) SQL-এর হুবহু কপি — migration 0001–0011 এগুলো চালায় | ✅ |
| `queries/*.sql` | ৬টা ফাইল — topic অনুযায়ী viva-র জন্য তৈরি query ও demo | ✅ |

মোট: ১৫টা টেবিল, ৮টা VIEW, ৮টা FUNCTION, ৭টা PROCEDURE (৬টা +
`sp_set_fk_action`), ১০টা TRIGGER, ৩টা EVENT, ৩টা ROLE আর ৩টা
ডাটাবেজ ব্যবহারকারী।

**বের করে রাখা ফাইল** (হাতে লেখা নয়, script-এ তৈরি):

| ফাইল | কী | কীভাবে আবার বানাবেন |
|---|---|---|
| `sql/schema_dump.sql` | পুরো schema এক ফাইলে — টেবিল, ভিউ, routine, trigger, event (সারি ছাড়া) | `.\db.ps1 -Dump` |
| `sql/ERD.md` | ER ডায়াগ্রাম (mermaid), ON DELETE তালিকা, প্রতিটা টেবিলের কলাম | `python sql\gen_erd.py` |
| `sql/10_seed.sql` | reference ডাটার INSERT | `node sql\gen_seed.js ..\moukamar_frontend\js sql\10_seed.sql` |

`schema_dump.sql`-এর এখনকার কপি পুরনো ৩০ টেবিলের। `migrate`-এর পর
`.\db.ps1 -Dump` আর `python sql\gen_erd.py` দুটোই আবার চালাতে হবে।

প্রতিটা `sql/NN_*.sql`-এর সাথে একটা `NN_*_down.sql` আছে — migration পেছনে
নিলে ওটা চলে।

**টেবিল কে বানায়:** Django migration (`python manage.py migrate`), যাতে ORM আর API ঠিকমতো চলে।
**বাকি সব** (CHECK, index, FK নিয়ম, view, procedure, function, trigger, event, grant) হাতে লেখা `sql/` ফাইলে — আর সেগুলোও `apps/dbschema`-র migration থেকে চলে। তাই `migrate` একটা কমান্ডেই পুরো ডাটাবেজ দাঁড়িয়ে যায়।
শেষে জমা দেওয়ার জন্য `mysqldump` দিয়ে পুরো `schema.sql` বের করে দেব।

### পুরনো ডাটাবেজ কীভাবে ১৫ টেবিলে যায়

`python manage.py migrate` এই ক্রমে চলে:

1. `dbschema` 0001–0011 — `sql/legacy/`-এর পুরনো SQL চালায়। নতুন
   ডাটাবেজেও পুরনো ধাপগুলো তাই ঠিকমতো চলে।
2. `dbschema` 0012_teardown — পুরনো view, function, procedure, trigger,
   event সরায়। এগুলো পুরনো টেবিলের উপর দাঁড়ানো, তাই আগে যেতে হয়।
3. প্রতিটা app-এর 0002 migration — টেবিল বদলায় আর পুরনো ডাটা নতুন
   কলামে কপি করে (যেমন `farmer_profiles` → `users`)। তারপর পুরনো
   টেবিল মোছে।
4. `dbschema` 0013_rebuild — `sql/`-এর নতুন ফাইলগুলো চালায়।

### একটা জরুরি কথা — Django-র `on_delete` ডাটাবেজে বসে না

Model-এ `on_delete=models.CASCADE` লেখা থাকলেও Django সেটা **Python-এ**
করে: আগে সন্তান সারিগুলো মুছে, তারপর মা-সারি। ডাটাবেজে প্রতিটা
FOREIGN KEY আসলে ডিফল্ট RESTRICT হয়ে বসে থাকে।

ফল: অ্যাপের ভেতর দিয়ে গেলে ঠিকই চলে, কিন্তু কেউ সরাসরি SQL দিয়ে
খামার মুছতে গেলে আটকে যায় — আর schema-তে `ON DELETE CASCADE` কোথাও
দেখা যায় না। `sql/04_fk_actions.sql` এই ফাঁকটা পূরণ করে।

Django-র তৈরি FK-র নামে hash থাকে (`hives_farm_id_b91a1af7_fk_farms_id`),
যা মেশিনে মেশিনে আলাদা — তাই নাম হাতে লেখা যায় না। `sp_set_fk_action`
procedure `information_schema` থেকে নাম খুঁজে, dynamic SQL (`PREPARE` /
`EXECUTE`) দিয়ে FK টা সরিয়ে নতুন নিয়মে বসায়।

---

## ৬. কোন MySQL topic কোথায় আছে

> presentation বা viva-তে স্যার কোনো topic দেখতে চাইলে এই তালিকা থেকে
> সোজা ফাইল আর demo বের করা যাবে।

| topic | কোথায় বানানো | কোথায় দেখাবেন |
|---|---|---|
| ER ডায়াগ্রাম, normalization (1NF→3NF) | `00_DESIGN.md`, `ERD.md` | দুটো ফাইলই |
| normalization-এর trade-off (lookup টেবিল বনাম CHECK বা constant) | `00_DESIGN.md` অংশ ২ | এই ফাইল |
| CREATE DATABASE, utf8mb4, collation | `01_create_database.sql` | `queries/00_inspect.sql` |
| Data type — DECIMAL, DATE, DATETIME, VARCHAR | সব টেবিল | `ERD.md`-এর কলামের তালিকা |
| PRIMARY KEY, AUTO_INCREMENT | সব টেবিল | `queries/00_inspect.sql` |
| FOREIGN KEY, ON DELETE CASCADE/SET NULL/RESTRICT | `04_fk_actions.sql` | `queries/01_constraints.sql` |
| UNIQUE constraint | model + `02_constraints.sql` | `queries/01_constraints.sql` |
| CHECK constraint | `02_constraints.sql` | `queries/01_constraints.sql` |
| NOT NULL, DEFAULT | সব টেবিল | `ERD.md` |
| M:N junction টেবিল (১টা) | `inspection_diseases` (`apps/farms/models.py`) | `queries/04_routines.sql`, `05_triggers.sql` |
| INSERT / UPDATE / DELETE | `10_seed.sql`, সব procedure | `queries/01`, `04` |
| JOIN — INNER, LEFT | `05_views.sql` | `queries/03_views.sql` |
| Aggregate — COUNT, SUM, AVG, MIN, MAX | `05_views.sql` | `queries/03_views.sql` |
| GROUP BY, HAVING | `05_views.sql` | `queries/03_views.sql` |
| GROUP_CONCAT | `v_farm_summary`, `v_disease_symptoms` | `queries/03_views.sql` |
| Subquery — scalar, correlated | `v_farm_summary`, `v_farmer_directory` | `queries/03_views.sql` |
| EXISTS / NOT EXISTS | `09_events.sql`, `FarmerList` | `queries/06_events_users.sql` |
| UNION / UNION ALL | `queries/00_inspect.sql` | ওই ফাইল |
| derived table (FROM-এর ভেতরে SELECT) | `v_hive_status` | `queries/01_constraints.sql` |
| CASE, IF, IFNULL, COALESCE, GREATEST | `05_views.sql`, `06_functions.sql` | `queries/03`, `04` |
| `ELT()` — মাসের নম্বর থেকে বাংলা নাম | `v_monthly_honey`, `ev_dearth_season_notice` | `05_views.sql`, `09_events.sql` |
| তারিখের function — DATEDIFF, TIMESTAMPDIFF, DATE_SUB | `05_views.sql` | `queries/03_views.sql` |
| string function — CONCAT, REPLACE, SUBSTRING, FORMAT | `06_functions.sql` | `queries/04_routines.sql` |
| VIEW (৮টা) | `05_views.sql` | `queries/03_views.sql` |
| ভিউয়ের উপর ভিউ | `v_overdue_hives`, `v_farmer_dashboard` | `queries/03_views.sql` |
| stored FUNCTION (৮টা) | `06_functions.sql` | `queries/04_routines.sql` |
| stored PROCEDURE (৬টা + `sp_set_fk_action`) | `07_procedures.sql`, `04_fk_actions.sql` | `queries/04_routines.sql` |
| IN / OUT প্যারামিটার | `sp_season_report` | `queries/04_routines.sql` |
| TRANSACTION — COMMIT, ROLLBACK | `sp_move_hive`, `sp_add_harvest` | `queries/01`, `03`, `05` |
| SAVEPOINT, আংশিক ROLLBACK | `sp_record_inspection` | `queries/04_routines.sql` |
| SIGNAL SQLSTATE (নিজের ভুলের বার্তা) | সব procedure, ৩টা trigger | `queries/04`, `05` |
| DECLARE HANDLER (EXIT, CONTINUE) | `07_procedures.sql` | `queries/04_routines.sql` |
| CURSOR + LOOP | `sp_notify_overdue_inspections` | `queries/04_routines.sql` |
| WHILE লুপ | `fn_bn_digits`, `sp_record_inspection` | `queries/04_routines.sql` |
| dynamic SQL — PREPARE / EXECUTE | `04_fk_actions.sql`, `11_users_grants.sql` | ওই দুই ফাইল |
| TRIGGER (১০টা) — BEFORE/AFTER, INSERT/UPDATE/DELETE | `08_triggers.sql` | `queries/05_triggers.sql` |
| OLD / NEW, `<=>` (NULL-safe তুলনা) | `08_triggers.sql` | `queries/05_triggers.sql` |
| audit / নিরীক্ষার হিসাব | `08_triggers.sql` → `hive_events` (kind = edit/delete) | `queries/05_triggers.sql` |
| EVENT (scheduled job, ৩টা) | `09_events.sql` | `queries/06_events_users.sql` |
| INDEX — single, composite, covering | `03_indexes.sql` | `queries/02_indexes.sql` |
| FULLTEXT index ও MATCH ... AGAINST | `03_indexes.sql` | `queries/02_indexes.sql` |
| EXPLAIN, EXPLAIN ANALYZE | — | `queries/02_indexes.sql` |
| recursive CTE (WITH RECURSIVE) | — | `queries/02_indexes.sql` |
| information_schema | সব `*_down.sql`, `gen_erd.py` | `queries/00_inspect.sql` |
| USER, ROLE, GRANT, REVOKE | `11_users_grants.sql` | `queries/06_events_users.sql` |
| mysqldump দিয়ে ব্যাকআপ | `db.ps1 -Dump` | `schema_dump.sql` |

### যে দুটো জিনিস ইচ্ছে করে দেখানো হয়েছে

**১. CHECK constraint-এর সীমা।** CHECK-এ `CURDATE()` চলে না আর অন্য
টেবিল দেখা যায় না। তাই "ভবিষ্যতের তারিখে মধু নয়", "ভরা ফ্রেম মোট
ফ্রেমের বেশি নয়" আর "এক বাক্সে দুজন চলতি রানী নয়" — এই তিনটে নিয়ম
trigger দিয়ে করতে হয়েছে। `02_constraints.sql`-এর শেষে কারণ লেখা আছে।

**২. Django-র `on_delete` ডাটাবেজে বসে না।** ORM Python-এ cascade করে,
ডাটাবেজে প্রতিটা FK RESTRICT হয়ে থাকে। `04_fk_actions.sql` সেটা ঠিক
করে — আর Django-র FK-র নামে hash থাকে বলে নামটা `information_schema`
থেকে খুঁজে dynamic SQL দিয়ে বদলাতে হয়েছে।
