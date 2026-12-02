-- ০০ — ডাটাবেজ পরিচিতি: টেবিল, ভিউ, routine, trigger, event, FK, CHECK, index, ব্যবহারকারী | চালান: .\db.ps1 -File queries\00_inspect.sql

-- ১. কোন ডাটাবেজে আছি, MySQL-এর কোন ভার্সন
SELECT '===== ১. ডাটাবেজ ও MySQL ভার্সন =====' AS ধাপ;
SELECT DATABASE() AS `চলতি ডাটাবেজ`, VERSION() AS `MySQL ভার্সন`, NOW() AS `এখন`;

-- ২. সব টেবিল — আমাদের অ্যাপের ১৫টা আগে, Django-র নিজের ৯টা পরে
SELECT '===== ২. সব টেবিল =====' AS ধাপ;
SELECT IF(TABLE_NAME LIKE 'auth\_%' OR TABLE_NAME LIKE 'django\_%'
          OR TABLE_NAME IN ('users_groups', 'users_user_permissions'),
          'Django-র নিজের', 'আমাদের অ্যাপের') AS `কার`,
       TABLE_NAME                AS `টেবিল`,
       TABLE_ROWS                AS `সারি (আনুমানিক)`,
       ENGINE                    AS `engine`,
       TABLE_COLLATION           AS `collation`
  FROM information_schema.TABLES
 WHERE TABLE_SCHEMA = DATABASE() AND TABLE_TYPE = 'BASE TABLE'
 ORDER BY `কার` = 'Django-র নিজের', TABLE_NAME;

SELECT SUM(t.own = 1) AS `আমাদের অ্যাপের`, SUM(t.own = 0) AS `Django-র নিজের`, COUNT(*) AS `মোট`
  FROM (SELECT IF(TABLE_NAME LIKE 'auth\_%' OR TABLE_NAME LIKE 'django\_%'
                  OR TABLE_NAME IN ('users_groups', 'users_user_permissions'), 0, 1) AS own
          FROM information_schema.TABLES
         WHERE TABLE_SCHEMA = DATABASE() AND TABLE_TYPE = 'BASE TABLE') t;

-- উপরের সারি-সংখ্যা MySQL-এর আনুমানিক হিসাব, তাই আমাদের ১৫টা টেবিলের আসল সংখ্যা UNION ALL দিয়ে গোনা
SELECT 'districts' AS `টেবিল`, COUNT(*) AS `আসল সারি` FROM districts
UNION ALL SELECT 'upazilas', COUNT(*) FROM upazilas
UNION ALL SELECT 'users', COUNT(*) FROM users
UNION ALL SELECT 'farms', COUNT(*) FROM farms
UNION ALL SELECT 'hives', COUNT(*) FROM hives
UNION ALL SELECT 'queens', COUNT(*) FROM queens
UNION ALL SELECT 'hive_events', COUNT(*) FROM hive_events
UNION ALL SELECT 'inspections', COUNT(*) FROM inspections
UNION ALL SELECT 'inspection_diseases', COUNT(*) FROM inspection_diseases
UNION ALL SELECT 'harvests', COUNT(*) FROM harvests
UNION ALL SELECT 'diseases', COUNT(*) FROM diseases
UNION ALL SELECT 'disease_steps', COUNT(*) FROM disease_steps
UNION ALL SELECT 'flora', COUNT(*) FROM flora
UNION ALL SELECT 'spray_alerts', COUNT(*) FROM spray_alerts
UNION ALL SELECT 'notifications', COUNT(*) FROM notifications;

-- ৩. সব VIEW
SELECT '===== ৩. সব VIEW =====' AS ধাপ;
SELECT TABLE_NAME AS `ভিউ` FROM information_schema.VIEWS
 WHERE TABLE_SCHEMA = DATABASE() ORDER BY TABLE_NAME;

-- ৪. সব stored PROCEDURE ও FUNCTION
SELECT '===== ৪. সব PROCEDURE ও FUNCTION =====' AS ধাপ;
SELECT ROUTINE_TYPE AS `ধরন`, ROUTINE_NAME AS `নাম`, CREATED AS `তৈরি`
  FROM information_schema.ROUTINES
 WHERE ROUTINE_SCHEMA = DATABASE() ORDER BY ROUTINE_TYPE, ROUTINE_NAME;

-- ৫. সব TRIGGER — কোন টেবিলে, কখন চলে
SELECT '===== ৫. সব TRIGGER =====' AS ধাপ;
SELECT TRIGGER_NAME        AS `ট্রিগার`,
       EVENT_OBJECT_TABLE  AS `টেবিল`,
       ACTION_TIMING       AS `কখন`,
       EVENT_MANIPULATION  AS `কোন কাজে`
  FROM information_schema.TRIGGERS
 WHERE TRIGGER_SCHEMA = DATABASE() ORDER BY EVENT_OBJECT_TABLE, ACTION_TIMING;

-- ৬. সব EVENT (scheduled job)
SELECT '===== ৬. সব EVENT =====' AS ধাপ;
SELECT EVENT_NAME AS `ইভেন্ট`, STATUS AS `অবস্থা`, INTERVAL_VALUE AS `প্রতি`,
       INTERVAL_FIELD AS `একক`, LAST_EXECUTED AS `শেষ চলেছে`
  FROM information_schema.EVENTS WHERE EVENT_SCHEMA = DATABASE();

-- ৭. সব FOREIGN KEY — কোন টেবিল কোন টেবিলের সাথে জোড়া
SELECT '===== ৭. সব FOREIGN KEY =====' AS ধাপ;
SELECT CONSTRAINT_NAME  AS `নাম`,
       CONCAT(TABLE_NAME, '.', COLUMN_NAME)                       AS `থেকে`,
       CONCAT(REFERENCED_TABLE_NAME, '.', REFERENCED_COLUMN_NAME) AS `যেখানে`
  FROM information_schema.KEY_COLUMN_USAGE
 WHERE TABLE_SCHEMA = DATABASE() AND REFERENCED_TABLE_NAME IS NOT NULL
 ORDER BY TABLE_NAME;

-- ৮. সব CHECK constraint
SELECT '===== ৮. সব CHECK constraint =====' AS ধাপ;
SELECT CONSTRAINT_NAME AS `নাম`, CHECK_CLAUSE AS `শর্ত`
  FROM information_schema.CHECK_CONSTRAINTS
 WHERE CONSTRAINT_SCHEMA = DATABASE();

-- ৯. সব INDEX — কোন টেবিলের কোন কলামে
SELECT '===== ৯. সব INDEX =====' AS ধাপ;
SELECT TABLE_NAME AS `টেবিল`, INDEX_NAME AS `ইনডেক্স`,
       GROUP_CONCAT(COLUMN_NAME ORDER BY SEQ_IN_INDEX) AS `কলাম`,
       IF(NON_UNIQUE = 0, 'UNIQUE', '-')               AS `ধরন`,
       INDEX_TYPE                                      AS `index type`
  FROM information_schema.STATISTICS
 WHERE TABLE_SCHEMA = DATABASE()
 GROUP BY TABLE_NAME, INDEX_NAME, NON_UNIQUE, INDEX_TYPE
 ORDER BY TABLE_NAME, INDEX_NAME;

-- ১০. একটা টেবিলের পুরো গঠন (নাম বদলে যেকোনো টেবিল দেখান)
SELECT '===== ১০. একটা টেবিলের গঠন (hives) =====' AS ধাপ;
DESCRIBE hives;
SHOW CREATE TABLE hives;

-- ১১. অ্যাপের ব্যবহারকারী (users টেবিল) — ডাটাবেজের নিজের user ও ROLE দেখুন queries\06_events_users.sql-এর ৫ নম্বর ধাপে
SELECT '===== ১১. অ্যাপের ব্যবহারকারী =====' AS ধাপ;
SELECT role AS `ভূমিকা`, COUNT(*) AS `কতজন`, SUM(is_active) AS `সক্রিয়`
  FROM users GROUP BY role ORDER BY role;

SELECT id, name AS `নাম`, phone AS `মোবাইল`, email AS `ইমেইল`, role AS `ভূমিকা`,
       IF(is_active, 'হ্যাঁ', 'না') AS `সক্রিয়`
  FROM users ORDER BY role, id;
