-- ০৩ — INDEX (খোঁজা দ্রুত করতে) | দেখুন: queries\02_indexes.sql

-- ১. FULLTEXT — রোগ ও লক্ষণ খোঁজা (diseases.html)
CREATE FULLTEXT INDEX ft_disease_search ON diseases (name, kind);

-- লক্ষণও disease_steps-এর সারি, তাই এই একটা FULLTEXT index-ই লক্ষণ, প্রতিরোধ আর চিকিৎসা সব খোঁজে
CREATE FULLTEXT INDEX ft_disease_step_text ON disease_steps (text);

-- ২. composite — "এই উপজেলার খামারিরা"
CREATE INDEX ix_user_role_upazila_active ON users (role, upazila_id, is_active);

-- ৩. covering index — বাক্সপ্রতি মোট মধু
CREATE INDEX ix_harvest_hive_kg ON harvests (hive_id, harvest_date, kg);

-- ৪. অপঠিত সতর্কতা, নতুনটা আগে
CREATE INDEX ix_notif_unread_recent ON notifications (recipient_id, unread, created_at);

-- ৫. খামারির সক্রিয় খামার
CREATE INDEX ix_farm_owner_status ON farms (owner_id, status);

-- আর index লাগে না: UNIQUE আর FOREIGN KEY-র কলামে MySQL নিজেই index বানায়

-- ---- যাচাই ----
SELECT TABLE_NAME                                       AS `টেবিল`,
       INDEX_NAME                                       AS `ইনডেক্স`,
       GROUP_CONCAT(COLUMN_NAME ORDER BY SEQ_IN_INDEX)  AS `কলাম`,
       INDEX_TYPE                                       AS `ধরন`
  FROM information_schema.STATISTICS
 WHERE TABLE_SCHEMA = DATABASE()
   AND (INDEX_NAME LIKE 'ft_%' OR INDEX_NAME LIKE 'ix_%')
 GROUP BY TABLE_NAME, INDEX_NAME, INDEX_TYPE
 ORDER BY TABLE_NAME, INDEX_NAME;
