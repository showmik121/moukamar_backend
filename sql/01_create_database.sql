-- ০১ — ডাটাবেজ তৈরি | চালান: .\db.ps1 -NoDb -File sql\01_create_database.sql

-- utf8mb4 — বাংলা যুক্তাক্ষরে ৪ বাইট লাগে, পুরনো utf8 রাখে ৩ বাইট
CREATE DATABASE IF NOT EXISTS moukhamar_db
  CHARACTER SET utf8mb4
  COLLATE utf8mb4_unicode_ci;

USE moukhamar_db;

-- EVENT scheduler চালু — sql/09_events.sql-এর কাজের জন্য লাগে
SET GLOBAL event_scheduler = ON;

-- যাচাই
SELECT SCHEMA_NAME                  AS `ডাটাবেজ`,
       DEFAULT_CHARACTER_SET_NAME   AS `charset`,
       DEFAULT_COLLATION_NAME       AS `collation`
  FROM information_schema.SCHEMATA
 WHERE SCHEMA_NAME = 'moukhamar_db';

SELECT @@event_scheduler AS `event scheduler`;
