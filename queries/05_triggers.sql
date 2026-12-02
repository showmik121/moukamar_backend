-- ০৫ — TRIGGER (পুরোটা একটা transaction-এ, শেষে ROLLBACK) | চালান: .\db.ps1 -Force -File queries\05_triggers.sql

SELECT '===== ১. আমাদের ১০টা trigger =====' AS ধাপ;

SELECT EVENT_OBJECT_TABLE                            AS `টেবিল`,
       TRIGGER_NAME                                  AS `ট্রিগার`,
       CONCAT(ACTION_TIMING, ' ', EVENT_MANIPULATION) AS `কখন চলে`
  FROM information_schema.TRIGGERS
 WHERE TRIGGER_SCHEMA = DATABASE()
 ORDER BY EVENT_OBJECT_TABLE, ACTION_TIMING;


-- নিরীক্ষার trigger এই variable থেকে জানে কে বদলাল (Django বসায়: apps/trust/middleware.py)
SET @app_user_id = (SELECT id FROM users WHERE phone = '01712345678');
SELECT @app_user_id AS `এখন যে ব্যবহারকারী হিসেবে কাজ করছি`;

-- এই demo-র আগে বাক্সের ইতিহাসের শেষ সারি — পরে শুধু নতুনগুলো দেখাতে
SET @ev0 = (SELECT IFNULL(MAX(id), 0) FROM hive_events);

START TRANSACTION;


SELECT '===== ২. স্প্রে নোটিশ → আপনা থেকে সবাইকে সতর্কতা =====' AS ধাপ;
-- alerts.html-এর "খবর পাঠান"-এর আসল কাজ: একটা সারি ঢোকালেই সতর্কতা নিজে তৈরি হয়

SELECT COUNT(*) AS `আগে সতর্কতা` FROM notifications WHERE kind = 'spray';

INSERT INTO spray_alerts (cropper_id, upazila_id, crop, spray_date,
                          spray_time, chemical, notes, created_at)
SELECT (SELECT id FROM users WHERE phone = '01812345678'),
       (SELECT upazila_id FROM users WHERE phone = '01712345678'),
       'সরিষা',
       DATE_ADD(CURDATE(), INTERVAL 3 DAY),
       'সকাল ৮টা', 'ইমিডাক্লোপ্রিড', 'trigger-এর demo', NOW();

SELECT COUNT(*) AS `পরে সতর্কতা` FROM notifications WHERE kind = 'spray';

SELECT u.name AS `কে পেল`, n.title AS শিরোনাম, n.body AS বিবরণ
  FROM notifications n
  JOIN users u ON u.id = n.recipient_id
 WHERE n.kind = 'spray'
 ORDER BY n.id DESC LIMIT 3;

-- Python-এ এই কাজের কোড নেই, শুধু SQL দিলেও খামারিরা জানতে পারেন


SELECT '===== ৩. বেশি ঝুঁকির রোগ পেলে আপনা থেকে সতর্কতা =====' AS ধাপ;

INSERT INTO inspections (hive_id, inspector_id, inspect_date, frames_filled,
                         state, queen_seen, eggs_seen, notes, created_at)
SELECT id, @app_user_id, CURDATE(), 4, 'দুর্বল', 1, 1, 'trigger demo', NOW()
  FROM hives WHERE code = 'MK-005';
SET @insp = LAST_INSERT_ID();

SELECT COUNT(*) AS `আগে রোগের সতর্কতা` FROM notifications WHERE kind = 'disease';

-- ফাউলব্রুড high-risk — তাই trigger সতর্কতা পাঠাবে
INSERT INTO inspection_diseases (inspection_id, disease_id, severity)
SELECT @insp, id, 'high' FROM diseases WHERE code = 'foulbrood';

-- পিঁপড়া low-risk — কোনো সতর্কতা হবে না
INSERT INTO inspection_diseases (inspection_id, disease_id, severity)
SELECT @insp, id, 'low' FROM diseases WHERE code = 'ant';

SELECT COUNT(*) AS `পরে রোগের সতর্কতা` FROM notifications WHERE kind = 'disease';

SELECT title AS শিরোনাম, body AS বিবরণ
  FROM notifications WHERE kind = 'disease' ORDER BY id DESC LIMIT 2;


SELECT '===== ৪. যে যাচাই CHECK দিয়ে করা যায় না =====' AS ধাপ;

SELECT '-- ভবিষ্যতের তারিখে মধু (CHECK-এ CURDATE() চলে না) --' AS নোট;
INSERT INTO harvests (hive_id, harvest_date, kg, moisture, notes, created_at)
SELECT id, DATE_ADD(CURDATE(), INTERVAL 7 DAY), 5.00, 18.0, '', NOW()
  FROM hives WHERE code = 'MK-001';

SELECT '-- ভরা ফ্রেম বাক্সের মোট ফ্রেমের বেশি (অন্য টেবিল দেখতে হয়) --' AS নোট;
INSERT INTO inspections (hive_id, inspect_date, frames_filled, state,
                         queen_seen, eggs_seen, notes, created_at)
SELECT id, DATE_SUB(CURDATE(), INTERVAL 1 DAY), 99, 'সবল', 1, 1, '', NOW()
  FROM hives WHERE code = 'MK-001';

SELECT '-- এক বাক্সে দুজন চলতি রানী (একই টেবিলের অন্য সারি দেখতে হয়) --' AS নোট;
INSERT INTO queens (hive_id, source, color_mark, installed_on, removed_on, note)
SELECT id, 'পরীক্ষা', 'নীল', CURDATE(), NULL, ''
  FROM hives WHERE code = 'MK-001';   -- MK-001-এ আগেই রানী আছে

SELECT '-- রানী সরানোর তারিখ বসানোর আগে --' AS নোট;
INSERT INTO queens (hive_id, source, color_mark, installed_on, removed_on, note)
SELECT id, 'পরীক্ষা', 'নীল', CURDATE(), DATE_SUB(CURDATE(), INTERVAL 10 DAY), ''
  FROM hives WHERE code = 'MK-003';


SELECT '===== ৫. রানীহীন বাক্সে রানী বসলে অবস্থা বদলায় =====' AS ধাপ;

SELECT code AS বাক্স, state AS অবস্থা FROM hives WHERE code = 'MK-009';

-- আইডি আগে আলাদা করে নেওয়া, নাহলে ERROR 1442 (trigger নিজের ডাকা টেবিল বদলাতে পারে না)
SET @h9 = (SELECT id FROM hives WHERE code = 'MK-009');

INSERT INTO queens (hive_id, source, color_mark, installed_on, removed_on, note)
VALUES (@h9, 'কৃষি অফিস', 'সবুজ', CURDATE(), NULL, '');

SELECT code AS বাক্স, state AS `অবস্থা (trigger বদলে দিল)`
  FROM hives WHERE code = 'MK-009';

-- trigger-এর UPDATE-ও নিরীক্ষার trigger ইতিহাসে লিখেছে (trigger থেকে trigger)
SELECT kind AS ধরন, note AS বিবরণ
  FROM hive_events WHERE id > @ev0 AND hive_id = @h9 ORDER BY id;


SELECT '===== ৬. নিরীক্ষা — কে কখন কী বদলাল (hive_events) =====' AS ধাপ;
-- hives আর harvests-এর প্রতিটা বদল-মোছা trigger ইতিহাসে লেখে (kind 'edit' বা 'delete')

-- বাক্সের অবস্থা বদল
UPDATE hives SET state = 'দুর্বল', filled = 4 WHERE code = 'MK-002';

-- একই মান আবার বসালে কিছু লেখা হয় না — trigger আগে দেখে কিছু বদলেছে কিনা
UPDATE hives SET state = 'দুর্বল', filled = 4 WHERE code = 'MK-002';

-- মধুর পরিমাণ সংশোধন
UPDATE harvests SET kg = 15.00
 WHERE id = (SELECT x FROM (SELECT MIN(id) AS x FROM harvests) AS t);

-- একটা মধুর এন্ট্রি মুছে ফেলা
DELETE FROM harvests
 WHERE id = (SELECT x FROM (SELECT MAX(id) AS x FROM harvests) AS t);

SELECT e.kind                               AS `ধরন`,
       IFNULL(h.code, '—')                  AS `বাক্স`,
       IFNULL(u.name, 'অ্যাপের বাইরে থেকে') AS `কে`,
       e.note                               AS `বিবরণ`
  FROM hive_events e
  LEFT JOIN hives h ON h.id = e.hive_id
  LEFT JOIN users u ON u.id = e.actor_id
 WHERE e.id > @ev0 AND e.kind IN ('edit', 'delete')
 ORDER BY e.id;


SELECT '===== ৭. @app_user_id না থাকলে actor NULL =====' AS ধাপ;
-- সরাসরি SQL চালালে variable ফাঁকা, তখন actor NULL কিন্তু হিসাব থাকে
SET @app_user_id = NULL;

UPDATE hives SET filled = 6 WHERE code = 'MK-002';

SELECT e.kind AS `ধরন`, e.note AS `বিবরণ`,
       IFNULL(u.name, '(জানা যায়নি — অ্যাপের বাইরে থেকে)') AS `কে`
  FROM hive_events e
  LEFT JOIN users u ON u.id = e.actor_id
 ORDER BY e.id DESC LIMIT 1;


SELECT '===== ৮. বাক্স মুছলেও তার ইতিহাস থাকে =====' AS ধাপ;
-- বাক্স মুছলে পুরনো ঘটনা থাকে (hive_id NULL), trigger একটা 'delete' সারি লেখে
SET @app_user_id = (SELECT id FROM users WHERE phone = '01712345678');
SET @h2 = (SELECT id FROM hives WHERE code = 'MK-002');

SELECT COUNT(*) AS `MK-002-এর ঘটনা (মোছার আগে)` FROM hive_events WHERE hive_id = @h2;

DELETE FROM hives WHERE code = 'MK-002';

SELECT COUNT(*) AS `hive_id = MK-002 এমন ঘটনা (মোছার পরে)` FROM hive_events WHERE hive_id = @h2;

SELECT e.kind AS `ধরন`, IFNULL(e.hive_id, 'NULL') AS `hive_id`, e.note AS `বিবরণ`
  FROM hive_events e
 WHERE e.id > @ev0
 ORDER BY e.id;


SELECT '===== ৯. trigger-এর কোড দেখা =====' AS ধাপ;
SHOW CREATE TRIGGER trg_spray_alert_fanout;


-- ১০. সব ফেরানো
ROLLBACK;

SELECT '===== ১০. ROLLBACK — সব আগের মতো =====' AS ধাপ;
-- trigger একই transaction-এ চলে, তাই ROLLBACK-এ তার লেখা ইতিহাসও ফিরে যায়
SELECT (SELECT COUNT(*) FROM hive_events WHERE id > @ev0) AS `নতুন ইতিহাস (০ হবে)`,
       (SELECT COUNT(*) FROM hives)         AS `বাক্স`,
       (SELECT COUNT(*) FROM notifications) AS `সতর্কতা`,
       (SELECT COUNT(*) FROM harvests)      AS `মধু সংগ্রহ`,
       (SELECT COUNT(*) FROM queens)        AS `রানী`,
       (SELECT state FROM hives WHERE code = 'MK-009') AS `MK-009 অবস্থা`;
