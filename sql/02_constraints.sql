-- ০২ — CHECK constraint (ভুল ডাটা ডাটাবেজেই আটকায়) | দেখুন: queries\01_constraints.sql

-- ১. মধু সংগ্রহ
ALTER TABLE harvests
  ADD CONSTRAINT chk_harvest_moisture
  CHECK (moisture IS NULL OR (moisture > 0 AND moisture <= 30));

-- শূন্য বা ঋণাত্মক পরিমাণ মধু অর্থহীন
ALTER TABLE harvests
  ADD CONSTRAINT chk_harvest_kg_positive
  CHECK (kg > 0);

-- এক বাক্স থেকে একবারে ৫০০ কেজি অসম্ভব — টাইপের ভুল ধরার জন্য
ALTER TABLE harvests
  ADD CONSTRAINT chk_harvest_kg_sane
  CHECK (kg <= 500);

-- ২. বাক্স
ALTER TABLE hives
  ADD CONSTRAINT chk_hive_filled_within_frames
  CHECK (filled <= frames);

ALTER TABLE hives
  ADD CONSTRAINT chk_hive_frames_range
  CHECK (frames BETWEEN 1 AND 40);

ALTER TABLE hives
  ADD CONSTRAINT chk_hive_state
  CHECK (state IN ('সবল', 'দুর্বল', 'রানীহীন'));

-- ৩. রানী
ALTER TABLE queens
  ADD CONSTRAINT chk_queen_dates
  CHECK (removed_on IS NULL OR removed_on >= installed_on);

-- ৪. পরিদর্শন
ALTER TABLE inspections
  ADD CONSTRAINT chk_inspection_frames_sane
  CHECK (frames_filled <= 40);

ALTER TABLE inspections
  ADD CONSTRAINT chk_inspection_state
  CHECK (state IN ('সবল', 'দুর্বল', 'রানীহীন'));

ALTER TABLE inspection_diseases
  ADD CONSTRAINT chk_inspection_disease_severity
  CHECK (severity IN ('low', 'mid', 'high'));

-- ৫. খামার
ALTER TABLE farms
  ADD CONSTRAINT chk_farm_status
  CHECK (status IN ('সক্রিয়', 'বিশ্রামে', 'বন্ধ'));

ALTER TABLE farms
  ADD CONSTRAINT chk_farm_type
  CHECK (farm_type IN ('স্থায়ী', 'ভ্রাম্যমাণ'));

-- বাংলাদেশের ভেতরের অক্ষাংশ-দ্রাঘিমাংশ (ম্যাপে ভুল জায়গায় পিন আটকায়)
ALTER TABLE farms
  ADD CONSTRAINT chk_farm_point_in_bd
  CHECK ((lat IS NULL AND lng IS NULL)
         OR (lat BETWEEN 20.5 AND 26.7 AND lng BETWEEN 88.0 AND 92.7));

ALTER TABLE districts
  ADD CONSTRAINT chk_district_point_in_bd
  CHECK ((lat IS NULL AND lng IS NULL)
         OR (lat BETWEEN 20.5 AND 26.7 AND lng BETWEEN 88.0 AND 92.7));

-- ৬. ব্যবহারকারী
ALTER TABLE users
  ADD CONSTRAINT chk_user_phone_format
  CHECK (phone IS NULL OR REGEXP_LIKE(phone, '^01[3-9][0-9]{8}$'));

ALTER TABLE users
  ADD CONSTRAINT chk_user_role
  CHECK (role IN ('farmer', 'cropper', 'admin'));

-- মোবাইল বা ইমেইল — অন্তত একটা থাকতেই হবে
ALTER TABLE users
  ADD CONSTRAINT chk_user_has_contact
  CHECK (phone IS NOT NULL OR email IS NOT NULL);

-- খামারির রেটিং, অভিজ্ঞতা আর খামারের ধরন এখন users টেবিলের কলাম
ALTER TABLE users
  ADD CONSTRAINT chk_user_rating_range
  CHECK (rating BETWEEN 0 AND 5);

ALTER TABLE users
  ADD CONSTRAINT chk_user_experience_sane
  CHECK (experience_years <= 80);

ALTER TABLE users
  ADD CONSTRAINT chk_user_farm_type
  CHECK (farm_type IN ('স্থায়ী', 'ভ্রাম্যমাণ'));

-- ৭. তথ্যভাণ্ডার
ALTER TABLE flora
  ADD CONSTRAINT chk_flora_bloom_range
  CHECK (bloom_from BETWEEN 1 AND 12 AND bloom_to BETWEEN 1 AND 12);

ALTER TABLE diseases
  ADD CONSTRAINT chk_disease_risk
  CHECK (risk IN ('high', 'mid', 'low'));

-- kind = 'symptom' মানে রোগের ছোট লক্ষণ
ALTER TABLE disease_steps
  ADD CONSTRAINT chk_disease_step_kind
  CHECK (kind IN ('symptom', 'sign', 'prevent', 'treat'));

ALTER TABLE disease_steps
  ADD CONSTRAINT chk_disease_step_no
  CHECK (step_no BETWEEN 1 AND 50);

-- ৮. সতর্কতা ও বাক্সের ইতিহাস
ALTER TABLE notifications
  ADD CONSTRAINT chk_notification_kind
  CHECK (kind IN ('spray', 'disease', 'inspection', 'other'));

-- 'edit' আর 'delete' লেখে sql/08_triggers.sql-এর নিরীক্ষার trigger
ALTER TABLE hive_events
  ADD CONSTRAINT chk_hive_event_kind
  CHECK (kind IN ('inspect', 'harvest', 'queen', 'move', 'disease', 'other',
                  'edit', 'delete'));

-- যা CHECK দিয়ে হয় না (ভবিষ্যতের তারিখ, অন্য টেবিল দেখা, দুই চলতি রানী) — এগুলো sql/08_triggers.sql-এ

-- ---- যাচাই ----
SELECT cc.CONSTRAINT_NAME AS `নাম`,
       tc.TABLE_NAME      AS `টেবিল`,
       cc.CHECK_CLAUSE    AS `শর্ত`
  FROM information_schema.CHECK_CONSTRAINTS cc
  JOIN information_schema.TABLE_CONSTRAINTS tc
       ON tc.CONSTRAINT_NAME = cc.CONSTRAINT_NAME
      AND tc.CONSTRAINT_SCHEMA = cc.CONSTRAINT_SCHEMA
 WHERE cc.CONSTRAINT_SCHEMA = DATABASE()
   AND cc.CONSTRAINT_NAME LIKE 'chk_%'
 ORDER BY tc.TABLE_NAME, cc.CONSTRAINT_NAME;
