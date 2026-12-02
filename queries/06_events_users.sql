-- =====================================================================
-- ০৬ — EVENT, ব্যবহারকারী ও অনুমতি
--
-- চালান:  .\db.ps1 -File queries\06_events_users.sql
--
-- EVENT-এর demo-তে একটা সমস্যা আছে: ওগুলো রাতে বা মাসের ১ তারিখে চলে,
-- এখন চালিয়ে দেখা যায় না। তাই এখানে event-এর ভেতরের query টা হাতে
-- চালিয়ে দেখানো হয় — ফল একই।
-- =====================================================================

SELECT '===== ১. scheduler চালু আছে কি =====' AS ধাপ;
-- এটা বন্ধ থাকলে event লেখা থাকলেও কখনো চলবে না — প্রথমে এটাই দেখা
SELECT @@event_scheduler AS `scheduler`,
       IF(@@event_scheduler = 'ON', 'হ্যাঁ, event চলবে',
          'না — SET GLOBAL event_scheduler = ON দিতে হবে') AS `অবস্থা`;


SELECT '===== ২. আমাদের ৩টা event =====' AS ধাপ;

SELECT EVENT_NAME                                            AS `ইভেন্ট`,
       CONCAT('প্রতি ', INTERVAL_VALUE, ' ', INTERVAL_FIELD)  AS `কত পরপর`,
       STARTS                                                AS `প্রথম চলবে`,
       IFNULL(LAST_EXECUTED, 'এখনো চলেনি')                   AS `শেষ চলেছে`,
       STATUS                                                AS `অবস্থা`,
       EVENT_COMMENT                                          AS `কী করে`
  FROM information_schema.EVENTS
 WHERE EVENT_SCHEMA = DATABASE()
 ORDER BY EVENT_NAME;


SELECT '===== ৩. রাতের event হাতে চালিয়ে দেখা =====' AS ধাপ;

START TRANSACTION;

SELECT code AS বাক্স, days_since_inspection AS `কত দিন দেখা হয়নি`
  FROM v_overdue_hives;

SELECT COUNT(*) AS `আগে সতর্কতা` FROM notifications WHERE kind = 'inspection';

-- ev_nightly_overdue_alerts-এর ভেতরে ঠিক এই query টাই আছে
INSERT INTO notifications (recipient_id, kind, title, body,
                           ref_table, ref_id, unread, created_at)
SELECT v.owner_id, 'inspection',
       CONCAT('পরিদর্শন বাকি — ', v.code),
       CONCAT(v.farm_name, ' খামারের ', v.code, ' বাক্স ',
              IF(v.days_since_inspection >= 999, 'কখনো পরিদর্শন হয়নি',
                 CONCAT(fn_bn_digits(v.days_since_inspection), ' দিন ধরে দেখা হয়নি')),
              '। একবার দেখে নিন।'),
       'hives', v.hive_id, 1, NOW()
  FROM v_overdue_hives v
 WHERE v.owner_id IS NOT NULL
   AND NOT EXISTS (SELECT 1 FROM notifications n
                    WHERE n.recipient_id = v.owner_id
                      AND n.kind = 'inspection'
                      AND n.ref_table = 'hives'
                      AND n.ref_id = v.hive_id
                      AND n.created_at >= DATE_SUB(NOW(), INTERVAL 7 DAY));

SELECT COUNT(*) AS `পরে সতর্কতা` FROM notifications WHERE kind = 'inspection';
SELECT title AS শিরোনাম, body AS বিবরণ
  FROM notifications WHERE kind = 'inspection' ORDER BY id DESC LIMIT 2;

SELECT '-- আবার চালালে ডুপ্লিকেট হয় না (NOT EXISTS পাহারা দিচ্ছে) --' AS নোট;
INSERT INTO notifications (recipient_id, kind, title, body,
                           ref_table, ref_id, unread, created_at)
SELECT v.owner_id, 'inspection', CONCAT('পরিদর্শন বাকি — ', v.code), '',
       'hives', v.hive_id, 1, NOW()
  FROM v_overdue_hives v
 WHERE v.owner_id IS NOT NULL
   AND NOT EXISTS (SELECT 1 FROM notifications n
                    WHERE n.recipient_id = v.owner_id
                      AND n.kind = 'inspection'
                      AND n.ref_table = 'hives'
                      AND n.ref_id = v.hive_id
                      AND n.created_at >= DATE_SUB(NOW(), INTERVAL 7 DAY));

SELECT ROW_COUNT() AS `দ্বিতীয়বার কত সারি ঢুকল`,
       '০ হওয়াই ঠিক' AS নোট;

ROLLBACK;


SELECT '===== ৪. ফুল কম মৌসুমের event-এর শর্ত =====' AS ধাপ;
-- ev_dearth_season_notice মাসের ১ তারিখে দেখে সামনের মাসে ফুল কম কিনা।
-- months টেবিল নেই — ১–১২ recursive CTE দিয়ে, নাম ELT দিয়ে (event-এর
-- ভেতরেও ঠিক এভাবেই নাম আসে)।
WITH RECURSIVE m (n) AS (
    SELECT 1
    UNION ALL
    SELECT n + 1 FROM m WHERE n < 12
)
SELECT m.n                                          AS `মাস নম্বর`,
       ELT(m.n, 'জানুয়ারি', 'ফেব্রুয়ারি', 'মার্চ', 'এপ্রিল', 'মে', 'জুন',
                'জুলাই', 'আগস্ট', 'সেপ্টেম্বর', 'অক্টোবর', 'নভেম্বর', 'ডিসেম্বর') AS `মাস`,
       IF(fn_is_dearth_month(m.n), 'ফুল কম', 'ফুল আছে') AS `অবস্থা`,
       IF(fn_is_dearth_month(m.n), 'খবর যাবে', '—')     AS `event কী করবে`
  FROM m
 ORDER BY m.n;

-- কোন ফুল কোন মাস থেকে কোন মাস (১২ → ২ মানে বছর পেরিয়ে)
SELECT name AS ফুল, bloom_from AS `থেকে`, bloom_to AS `পর্যন্ত`,
       IF(is_dearth, 'ফুল কম মৌসুম', '') AS নোট
  FROM flora
 ORDER BY bloom_from;


SELECT '===== ৫. ডাটাবেজের ব্যবহারকারী ও ROLE =====' AS ধাপ;

SELECT User AS `ব্যবহারকারী`, Host AS `কোথা থেকে ঢুকতে পারে`
  FROM mysql.user
 WHERE User LIKE 'mk\_%'
 ORDER BY User;

SELECT '-- কে কোন ROLE পেয়েছে --' AS নোট;
SELECT CONCAT(TO_USER, '@', TO_HOST) AS `ব্যবহারকারী`,
       FROM_USER                     AS `ROLE`
  FROM mysql.role_edges
 WHERE TO_USER LIKE 'mk\_%'
 ORDER BY TO_USER;


SELECT '===== ৬. কে কী করতে পারে =====' AS ধাপ;

SELECT '-- mk_role_app: পুরো ডাটাবেজ পড়া-লেখা + routine চালানো --' AS নোট;
SHOW GRANTS FOR 'mk_role_app';

SELECT '-- mk_role_readonly: শুধু পড়া --' AS নোট;
SHOW GRANTS FOR 'mk_role_readonly';

SELECT '-- mk_role_owner: সব --' AS নোট;
SHOW GRANTS FOR 'mk_role_owner';


SELECT '===== ৭. অ্যাপ কোন স্তরে লিখতে পারে =====' AS ধাপ;
-- লেখার অনুমতি পুরো database-এর উপর একটা GRANT দিয়ে (moukhamar_db.*)।
-- আগে audit_log-কে বাদ দিতে টেবিল ধরে ধরে GRANT দিতে হতো; এখন
-- নিরীক্ষার হিসাব hive_events-এ, যেখানে অ্যাপ নিজেও লেখে — তাই বাদ
-- দেওয়ার কিছু নেই।
SELECT TABLE_SCHEMA   AS `ডাটাবেজ`,
       PRIVILEGE_TYPE AS `অনুমতি`
  FROM information_schema.SCHEMA_PRIVILEGES
 WHERE GRANTEE LIKE '%mk_role_app%'
 ORDER BY PRIVILEGE_TYPE;

SELECT '-- trigger চলে DEFINER-এর অনুমতিতে, যে ডেকেছে তার নয় --' AS নোট;
SELECT TRIGGER_NAME AS `ট্রিগার`, DEFINER AS `কার অনুমতিতে চলে`
  FROM information_schema.TRIGGERS
 WHERE TRIGGER_SCHEMA = DATABASE()
   AND TRIGGER_NAME IN ('trg_hive_after_update', 'trg_hive_after_delete',
                        'trg_harvest_after_update', 'trg_harvest_after_delete')
 ORDER BY TRIGGER_NAME;


SELECT '===== ৮. হাতে পরীক্ষা করে দেখতে =====' AS ধাপ;
SELECT 'PowerShell-এ চালান:' AS `কীভাবে`;
SELECT '$env:MYSQL_PWD="mk_report_local_only"; mysql -u mk_report -h localhost -D moukhamar_db -e "UPDATE hives SET filled=1"' AS `শুধু-পড়া ব্যবহারকারী`;
SELECT 'ফল: ERROR 1142 — UPDATE command denied' AS `যা হবে`;
