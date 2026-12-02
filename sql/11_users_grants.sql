-- ১১ — DATABASE USER, ROLE ও GRANT (app, readonly, owner) | দেখুন: queries\06_events_users.sql

-- ১. ROLE তৈরি
DROP ROLE IF EXISTS 'mk_role_app';
DROP ROLE IF EXISTS 'mk_role_readonly';
DROP ROLE IF EXISTS 'mk_role_owner';

CREATE ROLE 'mk_role_app';
CREATE ROLE 'mk_role_readonly';
CREATE ROLE 'mk_role_owner';


-- ২. mk_role_app — অ্যাপের ভূমিকা
GRANT SELECT ON moukhamar_db.* TO 'mk_role_app';
GRANT EXECUTE ON moukhamar_db.* TO 'mk_role_app';

-- সব টেবিলে সারি লেখা-বদলানো-মোছার অনুমতি, database-স্তরের একটা GRANT-এ
GRANT INSERT, UPDATE, DELETE ON moukhamar_db.* TO 'mk_role_app';


-- ৩. mk_role_readonly — শুধু পড়া
GRANT SELECT ON moukhamar_db.* TO 'mk_role_readonly';


-- ৪. mk_role_owner — সব
GRANT ALL PRIVILEGES ON moukhamar_db.* TO 'mk_role_owner';


-- ৫. ব্যবহারকারী তৈরি ও ROLE দেওয়া
CREATE USER IF NOT EXISTS 'mk_app'@'localhost'
    IDENTIFIED BY 'mk_app_local_only';
CREATE USER IF NOT EXISTS 'mk_report'@'localhost'
    IDENTIFIED BY 'mk_report_local_only';
CREATE USER IF NOT EXISTS 'mk_owner'@'localhost'
    IDENTIFIED BY 'mk_owner_local_only';

GRANT 'mk_role_app'      TO 'mk_app'@'localhost';
GRANT 'mk_role_readonly' TO 'mk_report'@'localhost';
GRANT 'mk_role_owner'    TO 'mk_owner'@'localhost';

-- DEFAULT ROLE — লগ ইন করলেই ROLE চালু হয়, SET ROLE লিখতে হয় না
SET DEFAULT ROLE ALL TO 'mk_app'@'localhost';
SET DEFAULT ROLE ALL TO 'mk_report'@'localhost';
SET DEFAULT ROLE ALL TO 'mk_owner'@'localhost';

FLUSH PRIVILEGES;


-- ---- যাচাই ----
SELECT '--- কারা আছে ---' AS নোট;
SELECT User AS `ব্যবহারকারী`, Host AS `কোথা থেকে`,
       IF(account_locked = 'Y', 'লক', 'খোলা') AS `অবস্থা`
  FROM mysql.user
 WHERE User LIKE 'mk\_%'
 ORDER BY User;

SELECT '--- কে কোন ROLE পেয়েছে ---' AS নোট;
SELECT CONCAT(TO_USER, '@', TO_HOST)   AS `ব্যবহারকারী`,
       FROM_USER                       AS `ROLE`
  FROM mysql.role_edges
 WHERE TO_USER LIKE 'mk\_%'
 ORDER BY TO_USER;

SELECT '--- mk_role_app কী কী করতে পারে ---' AS নোট;
SHOW GRANTS FOR 'mk_role_app';

SELECT '--- mk_app কী কী করতে পারে (ROLE সহ) ---' AS নোট;
SHOW GRANTS FOR 'mk_app'@'localhost' USING 'mk_role_app';

SELECT '--- mk_report শুধু পড়তে পারে ---' AS নোট;
SHOW GRANTS FOR 'mk_role_readonly';


-- অ্যাপ mk_app দিয়ে চালাতে .env-এ DB_USER=mk_app দিন, migrate চালাতে owner লাগবে
