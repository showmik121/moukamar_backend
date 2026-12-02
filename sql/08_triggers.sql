-- =====================================================================
-- ০৮ — TRIGGER
--
-- TRIGGER হলো টেবিলের সাথে বাঁধা কোড — INSERT/UPDATE/DELETE হলেই
-- নিজে থেকে চলে। কেউ ডাকতে হয় না, এমনকি অ্যাপ বাইপাস করে সরাসরি
-- SQL দিলেও চলে। তাই যে নিয়মগুলো কোনোভাবেই ফাঁকি দেওয়া চলবে না,
-- সেগুলো এখানে।
--
-- এই ফাইলে ১০টা trigger, চার ভাগে:
--   ক. আপনা থেকে কাজ হওয়া — স্প্রে নোটিশ থেকে এলাকার সবাইকে সতর্কতা,
--      বেশি ঝুঁকির রোগ পেলে মালিককে সতর্কতা।
--   খ. যে যাচাই CHECK constraint দিয়ে করা যায় না — অন্য টেবিল দেখতে
--      হয় বা CURDATE() লাগে।
--   গ. অবস্থা মিলিয়ে রাখা — রানীহীন বাক্সে রানী বসলে অবস্থা বদল।
--   ঘ. নিরীক্ষা (audit) — বাক্স আর মধু সংগ্রহের প্রতিটা বদল ও মোছা,
--      কে কখন করল। হিসাবটা লেখা হয় hive_events-এ (kind 'edit' বা
--      'delete') — আলাদা audit_log টেবিল আর নেই, বাক্সের ইতিহাসেই
--      সব এক জায়গায়।
--
-- গুরুত্বপূর্ণ: ক-এর কাজগুলো শুধু trigger করে, Python-এ একই কাজের
-- কোড রাখা হয়নি (apps/alerts/views.py) — নাহলে একই কাজ দুবার হতো।
--
-- চালান:  .\db.ps1 -File sql\08_triggers.sql
-- দেখুন:  .\db.ps1 -File queries\05_triggers.sql
-- =====================================================================

DELIMITER $$

-- =====================================================================
-- ক. আপনা থেকে হওয়া কাজ
-- =====================================================================

-- ---------------------------------------------------------------------
-- ১. স্প্রে নোটিশ → ওই উপজেলার সব খামারিকে সতর্কতা
-- ---------------------------------------------------------------------
-- frontend-এর alerts.html-এ কৃষক form পূরণ করে "খবর পাঠান" চাপলে
-- এলাকার খামারিরা জানতে পারেন — এটাই সেই কাজ।
-- INSERT ... SELECT দিয়ে একবারেই সবার জন্য সারি তৈরি হয়।
-- ফসলের নাম এখন spray_alerts-এরই লেখা (crop), আলাদা crops টেবিল নেই।
DROP TRIGGER IF EXISTS trg_spray_alert_fanout $$

CREATE TRIGGER trg_spray_alert_fanout
AFTER INSERT ON spray_alerts
FOR EACH ROW
BEGIN
    INSERT INTO notifications (recipient_id, kind, title, body,
                               ref_table, ref_id, unread, created_at)
    SELECT u.id,
           'spray',
           CONCAT('কীটনাশক স্প্রে — ', up.name),
           CONCAT(DATE_FORMAT(NEW.spray_date, '%d-%m-%Y'), ' তারিখে ',
                  NEW.crop, ' খেতে স্প্রে হবে (কৃষক: ', cu.name,
                  ')। বাক্স ঢেকে রাখুন।'),
           'spray_alerts',
           NEW.id,
           1,
           NOW()
      FROM users u
      JOIN upazilas up ON up.id = NEW.upazila_id
      JOIN users cu    ON cu.id = NEW.cropper_id
     WHERE u.role = 'farmer'
       AND u.upazila_id = NEW.upazila_id
       AND u.is_active = 1;
END $$


-- ---------------------------------------------------------------------
-- ২. বেশি ঝুঁকির রোগ পাওয়া গেলে মালিককে জানানো
-- ---------------------------------------------------------------------
-- পরিদর্শনে ভ্যারোয়া মাইট বা ফাউলব্রুডের মতো high-risk রোগ পাওয়া
-- গেলে সাথে সাথে সতর্কতা — যেভাবেই এন্ট্রি হোক।
DROP TRIGGER IF EXISTS trg_inspection_disease_notify $$

CREATE TRIGGER trg_inspection_disease_notify
AFTER INSERT ON inspection_diseases
FOR EACH ROW
BEGIN
    DECLARE v_risk    VARCHAR(5);
    DECLARE v_disease VARCHAR(100);
    DECLARE v_owner   BIGINT DEFAULT NULL;
    DECLARE v_code    VARCHAR(20);
    DECLARE v_farm    VARCHAR(120);

    SELECT risk, name INTO v_risk, v_disease
      FROM diseases WHERE id = NEW.disease_id;

    IF v_risk = 'high' THEN
        SELECT f.owner_id, h.code, f.name
          INTO v_owner, v_code, v_farm
          FROM inspections i
          JOIN hives h ON h.id = i.hive_id
          JOIN farms f ON f.id = h.farm_id
         WHERE i.id = NEW.inspection_id;

        IF v_owner IS NOT NULL THEN
            INSERT INTO notifications (recipient_id, kind, title, body,
                                       ref_table, ref_id, unread, created_at)
            VALUES (v_owner, 'disease',
                    CONCAT('বেশি ঝুঁকির রোগ — ', v_disease),
                    CONCAT(v_farm, ' খামারের ', v_code, ' বাক্সে ', v_disease,
                           ' পাওয়া গেছে। দ্রুত ব্যবস্থা নিন।'),
                    'inspection_diseases', NEW.id, 1, NOW());
        END IF;
    END IF;
END $$


-- =====================================================================
-- খ. যে যাচাই CHECK constraint দিয়ে করা যায় না
-- =====================================================================
-- CHECK-এর দুটো সীমা:
--   ১. CURDATE()-এর মতো বদলে যাওয়া function ব্যবহার করতে পারে না
--      (পুরনো সারি একদিন পরে অবৈধ হয়ে যেত)
--   ২. অন্য টেবিল বা একই টেবিলের অন্য সারি দেখতে পারে না (subquery নেই)
-- এই দুই ধরনের নিয়ম trigger দিয়ে করতে হয়।
--
-- লক্ষ করুন: sql/07_procedures.sql-এর procedure গুলোতেও একই যাচাই আছে।
-- ওটা ইচ্ছাকৃত — procedure অ্যাপের পথে আগেই পরিষ্কার বাংলা বার্তা দেয়,
-- আর trigger সেই পথ এড়িয়ে সরাসরি SQL দিলেও শেষ রক্ষাকবচ হিসেবে থাকে।

-- ---------------------------------------------------------------------
-- ৩. ভবিষ্যতের তারিখে মধু সংগ্রহ নয়
-- ---------------------------------------------------------------------
DROP TRIGGER IF EXISTS trg_harvest_before_insert $$

CREATE TRIGGER trg_harvest_before_insert
BEFORE INSERT ON harvests
FOR EACH ROW
BEGIN
    IF NEW.harvest_date > CURDATE() THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'ভবিষ্যতের তারিখে মধু সংগ্রহ লেখা যায় না';
    END IF;
END $$


-- ---------------------------------------------------------------------
-- ৪. পরিদর্শন — ভবিষ্যতের তারিখ নয়, আর ভরা ফ্রেম বাক্সের বেশি নয়
-- ---------------------------------------------------------------------
-- দ্বিতীয় যাচাইটা অন্য টেবিল (hives) দেখতে হয়, তাই CHECK-এ অসম্ভব।
DROP TRIGGER IF EXISTS trg_inspection_before_insert $$

CREATE TRIGGER trg_inspection_before_insert
BEFORE INSERT ON inspections
FOR EACH ROW
BEGIN
    DECLARE v_frames SMALLINT UNSIGNED DEFAULT NULL;

    IF NEW.inspect_date > CURDATE() THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'ভবিষ্যতের তারিখে পরিদর্শন লেখা যায় না';
    END IF;

    SELECT frames INTO v_frames FROM hives WHERE id = NEW.hive_id;

    IF v_frames IS NOT NULL AND NEW.frames_filled > v_frames THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'ভরা ফ্রেম বাক্সের মোট ফ্রেমের বেশি হতে পারে না';
    END IF;
END $$


-- ---------------------------------------------------------------------
-- ৫. এক বাক্সে একসাথে দুজন চলতি রানী নয়
-- ---------------------------------------------------------------------
-- একই টেবিলের অন্য সারি দেখতে হয়, তাই CHECK-এ অসম্ভব।
-- v_hive_status ভিউ "চলতি রানী" বলতে removed_on IS NULL বোঝে — দুটো
-- থাকলে ভিউ সারি গুণ করে ফেলত, তাই এই পাহারা দরকার।
DROP TRIGGER IF EXISTS trg_queen_before_insert $$

CREATE TRIGGER trg_queen_before_insert
BEFORE INSERT ON queens
FOR EACH ROW
BEGIN
    DECLARE v_active INT DEFAULT 0;

    IF NEW.removed_on IS NULL THEN
        SELECT COUNT(*) INTO v_active
          FROM queens
         WHERE hive_id = NEW.hive_id AND removed_on IS NULL;

        IF v_active > 0 THEN
            SIGNAL SQLSTATE '45000'
                SET MESSAGE_TEXT = 'এই বাক্সে আগেই একজন চলতি রানী আছে';
        END IF;
    END IF;

    IF NEW.removed_on IS NOT NULL AND NEW.removed_on < NEW.installed_on THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'রানী সরানোর তারিখ বসানোর তারিখের আগে হতে পারে না';
    END IF;
END $$


-- =====================================================================
-- গ. অবস্থা মিলিয়ে রাখা
-- =====================================================================

-- ---------------------------------------------------------------------
-- ৬. রানীহীন বাক্সে রানী বসলে অবস্থা আর "রানীহীন" থাকবে না
-- ---------------------------------------------------------------------
-- sp_new_queen-ও এটা করে। কিন্তু কেউ সরাসরি SQL দিয়ে রানী বসালে
-- বাক্সটা "রানীহীন" লেখা থেকে যেত — তখন ভিউ বলত রানী আছে, অথচ
-- অবস্থা রানীহীন। এই trigger সেই অসঙ্গতি আটকায়।
--
-- একটা সীমা মনে রাখতে হবে: এই trigger `hives` বদলায়, তাই যে
-- statement একে ডাকে সেটা `hives` পড়তে পারবে না। অর্থাৎ
--     INSERT INTO queens (...) SELECT id, ... FROM hives WHERE ...
-- লিখলে MySQL ERROR 1442 দেবে। আইডিটা আগে আলাদা করে নিয়ে
-- VALUES দিয়ে INSERT করতে হবে — ORM আর sp_new_queen দুটোই সেটাই করে।
-- (hives বদলালে নিচের ৭ নম্বর trigger আবার hive_events-এ লেখে, তাই
-- এই INSERT-এ hive_events পড়াও চলবে না।)
DROP TRIGGER IF EXISTS trg_queen_after_insert $$

CREATE TRIGGER trg_queen_after_insert
AFTER INSERT ON queens
FOR EACH ROW
BEGIN
    IF NEW.removed_on IS NULL THEN
        UPDATE hives
           SET state = 'দুর্বল'
         WHERE id = NEW.hive_id AND state = 'রানীহীন';
    END IF;
END $$


-- =====================================================================
-- ঘ. নিরীক্ষা — কে কোন বাক্স বা মধুর হিসাব কখন বদলাল, মুছল
-- =====================================================================
-- হিসাবটা লেখা হয় hive_events-এ — বাক্সের ইতিহাসের সেই একই টেবিলে,
-- যেখানে পরিদর্শন, রানী বদল, স্থান বদলের ঘটনাও থাকে। আগে এর জন্য
-- আলাদা audit_log টেবিল ছিল (JSON-এ আগের ও নতুন মান); এখন প্রতিটা
-- বদল একটা ছোট বাংলা লাইন — শুধু যা বদলেছে, "আগে → পরে":
--     kind = 'edit'    → UPDATE   (যেমন "অবস্থা সবল → দুর্বল; ভরা ফ্রেম ৬ → ৪")
--     kind = 'delete'  → DELETE   (মোছা সারির মূল তথ্যসহ)
-- note কলামে ৩০০ অক্ষরের বেশি ধরে না, তাই LEFT(..., 300)।
--
-- এই সারিগুলো Python লেখে না, পুরোটাই trigger। তাই অ্যাপ বাইপাস করে
-- কেউ সরাসরি SQL দিয়ে বদলালেও হিসাব থেকে যায়।
--
-- বাক্স মুছলে কী হয়: hive_events.hive_id-তে ON DELETE SET NULL
-- (sql/04_fk_actions.sql) — বাক্সের পুরনো ঘটনাগুলো মোছে না, শুধু
-- hive_id ফাঁকা হয়। 'delete' সারিটাও hive_id = NULL দিয়ে লেখা হয়
-- (বাক্সটা তো আর নেই), বাক্সের কোড থাকে note-এ।
--
-- "কে বদলাল" জানার উপায়: ডাটাবেজ তো অ্যাপের ব্যবহারকারীকে চেনে না।
-- তাই প্রতিটা request-এর শুরুতে Django `SET @app_user_id = <id>` চালায়
-- (apps/trust/middleware.py), আর trigger সেটা পড়ে। সরাসরি SQL দিলে
-- variable-টা ফাঁকা থাকে, তখন actor NULL — সেটাও তথ্য।
--
-- সাবধানতা: @app_user_id-তে পুরনো বা ভুল id থাকলে FOREIGN KEY ভাঙত,
-- তাই subquery দিয়ে আসল id হলেই বসানো হয়, নাহলে NULL।
--
-- MySQL-এর ১৪৪২ নিয়ম: trigger এমন টেবিল বদলাতে পারে না, যেটা তাকে
-- ডাকা statement-টা নিজেই পড়ছে বা লিখছে। এই চারটা trigger
-- hive_events-এ লেখে, তাই hives বা harvests বদলানো/মোছার statement-এ
-- hive_events পড়া চলবে না — যেমন
--     UPDATE hives SET ... WHERE id IN (SELECT hive_id FROM hive_events ...)
-- লিখলে ERROR 1442। আইডিগুলো আগে আলাদা করে নিয়ে তারপর UPDATE করতে
-- হবে। বাক্স মুছলে পুরনো ঘটনার hive_id যে NULL হয়, সেটা InnoDB-র
-- FOREIGN KEY নিজে করে, statement-এর অংশ নয় — তাই delete trigger-এর
-- লেখার সাথে ঠোকাঠুকি হয় না।

-- ---------------------------------------------------------------------
-- ৭ ও ৮. বাক্সের বদল ও মোছা
-- ---------------------------------------------------------------------
DROP TRIGGER IF EXISTS trg_hive_after_update $$

CREATE TRIGGER trg_hive_after_update
AFTER UPDATE ON hives
FOR EACH ROW
BEGIN
    -- কিছু আসলেই বদলালে তবেই লেখা — created_at ছোঁয়ার জন্য নয়
    IF NOT (OLD.code <=> NEW.code AND OLD.farm_id <=> NEW.farm_id
            AND OLD.state <=> NEW.state AND OLD.frames <=> NEW.frames
            AND OLD.filled <=> NEW.filled AND OLD.species <=> NEW.species) THEN
        INSERT INTO hive_events (hive_id, actor_id, event_date, kind, note, created_at)
        VALUES (NEW.id,
                (SELECT id FROM users WHERE id = @app_user_id),
                CURDATE(),
                'edit',
                -- CONCAT_WS NULL বাদ দেয় — তাই যে ঘর বদলায়নি সেটা IF দিয়ে
                -- NULL করে দিলেই লাইনে শুধু বদলানো ঘরগুলো থাকে
                LEFT(CONCAT('বাক্স ', NEW.code, ' বদলানো হলো — ',
                            CONCAT_WS('; ',
                                IF(OLD.code <=> NEW.code, NULL,
                                   CONCAT('কোড ', OLD.code, ' → ', NEW.code)),
                                IF(OLD.farm_id <=> NEW.farm_id, NULL,
                                   CONCAT('খামার ',
                                          IFNULL((SELECT name FROM farms WHERE id = OLD.farm_id), '?'),
                                          ' → ',
                                          IFNULL((SELECT name FROM farms WHERE id = NEW.farm_id), '?'))),
                                IF(OLD.state <=> NEW.state, NULL,
                                   CONCAT('অবস্থা ', OLD.state, ' → ', NEW.state)),
                                IF(OLD.frames <=> NEW.frames, NULL,
                                   CONCAT('ফ্রেম ', fn_bn_digits(OLD.frames),
                                          ' → ', fn_bn_digits(NEW.frames))),
                                IF(OLD.filled <=> NEW.filled, NULL,
                                   CONCAT('ভরা ফ্রেম ', fn_bn_digits(OLD.filled),
                                          ' → ', fn_bn_digits(NEW.filled))),
                                IF(OLD.species <=> NEW.species, NULL,
                                   CONCAT('প্রজাতি ', OLD.species, ' → ', NEW.species)))),
                     300),
                NOW());
    END IF;
END $$

DROP TRIGGER IF EXISTS trg_hive_after_delete $$

CREATE TRIGGER trg_hive_after_delete
AFTER DELETE ON hives
FOR EACH ROW
BEGIN
    -- বাক্সটা আর নেই, তাই hive_id NULL — কোন বাক্স ছিল সেটা note-এ
    INSERT INTO hive_events (hive_id, actor_id, event_date, kind, note, created_at)
    VALUES (NULL,
            (SELECT id FROM users WHERE id = @app_user_id),
            CURDATE(),
            'delete',
            LEFT(CONCAT('বাক্স ', OLD.code, ' মোছা হলো — খামার ',
                        IFNULL((SELECT name FROM farms WHERE id = OLD.farm_id), '?'),
                        ', অবস্থা ', OLD.state,
                        ', ভরা ফ্রেম ', fn_bn_digits(OLD.filled),
                        '/', fn_bn_digits(OLD.frames),
                        ', প্রজাতি ', OLD.species),
                 300),
            NOW());
END $$


-- ---------------------------------------------------------------------
-- ৯ ও ১০. মধু সংগ্রহের বদল ও মোছা
-- ---------------------------------------------------------------------
-- মধুর হিসাব নিয়েই সবচেয়ে বেশি প্রশ্ন ওঠে, তাই এটার প্রতিটা বদল রাখা।
-- ঘটনাটা যে বাক্সের মধু, সেই বাক্সের ইতিহাসে বসে।
DROP TRIGGER IF EXISTS trg_harvest_after_update $$

CREATE TRIGGER trg_harvest_after_update
AFTER UPDATE ON harvests
FOR EACH ROW
BEGIN
    DECLARE v_old_code VARCHAR(20);
    DECLARE v_new_code VARCHAR(20);

    IF NOT (OLD.kg <=> NEW.kg AND OLD.moisture <=> NEW.moisture
            AND OLD.harvest_date <=> NEW.harvest_date
            AND OLD.hive_id <=> NEW.hive_id) THEN
        SET v_old_code = (SELECT code FROM hives WHERE id = OLD.hive_id);
        SET v_new_code = (SELECT code FROM hives WHERE id = NEW.hive_id);

        INSERT INTO hive_events (hive_id, actor_id, event_date, kind, note, created_at)
        VALUES (NEW.hive_id,
                (SELECT id FROM users WHERE id = @app_user_id),
                CURDATE(),
                'edit',
                LEFT(CONCAT('বাক্স ', IFNULL(v_new_code, '?'),
                            '-এর মধু সংগ্রহ বদলানো হলো — ',
                            CONCAT_WS('; ',
                                IF(OLD.hive_id <=> NEW.hive_id, NULL,
                                   CONCAT('বাক্স ', IFNULL(v_old_code, '?'),
                                          ' → ', IFNULL(v_new_code, '?'))),
                                IF(OLD.harvest_date <=> NEW.harvest_date, NULL,
                                   CONCAT('তারিখ ',
                                          fn_bn_digits(DATE_FORMAT(OLD.harvest_date, '%d-%m-%Y')),
                                          ' → ',
                                          fn_bn_digits(DATE_FORMAT(NEW.harvest_date, '%d-%m-%Y')))),
                                IF(OLD.kg <=> NEW.kg, NULL,
                                   CONCAT('মধু ', fn_kg_bn(OLD.kg), ' → ', fn_kg_bn(NEW.kg))),
                                IF(OLD.moisture <=> NEW.moisture, NULL,
                                   CONCAT('আর্দ্রতা ', IFNULL(fn_bn_digits(OLD.moisture), '—'),
                                          ' → ', IFNULL(fn_bn_digits(NEW.moisture), '—'))))),
                     300),
                NOW());
    END IF;
END $$

DROP TRIGGER IF EXISTS trg_harvest_after_delete $$

CREATE TRIGGER trg_harvest_after_delete
AFTER DELETE ON harvests
FOR EACH ROW
BEGIN
    DECLARE v_hive_id BIGINT DEFAULT NULL;
    DECLARE v_code    VARCHAR(20) DEFAULT NULL;

    -- সাধারণত বাক্সটা তখনো আছে (অ্যাপ আগে মধুর সারি মোছে, তারপর
    -- বাক্স)। না থাকলে hive_id NULL — নাহলে FOREIGN KEY ভাঙত।
    SET v_hive_id = (SELECT id FROM hives WHERE id = OLD.hive_id);
    SET v_code    = (SELECT code FROM hives WHERE id = OLD.hive_id);

    INSERT INTO hive_events (hive_id, actor_id, event_date, kind, note, created_at)
    VALUES (v_hive_id,
            (SELECT id FROM users WHERE id = @app_user_id),
            CURDATE(),
            'delete',
            LEFT(CONCAT('বাক্স ', IFNULL(v_code, CONCAT('#', OLD.hive_id)),
                        '-এর মধু সংগ্রহ মোছা হলো — ',
                        fn_bn_digits(DATE_FORMAT(OLD.harvest_date, '%d-%m-%Y')),
                        ' তারিখের ', fn_kg_bn(OLD.kg),
                        IF(OLD.moisture IS NULL, '',
                           CONCAT(', আর্দ্রতা ', fn_bn_digits(OLD.moisture)))),
                 300),
            NOW());
END $$

DELIMITER ;

-- ---- যাচাই ----
SELECT TRIGGER_NAME        AS `ট্রিগার`,
       EVENT_OBJECT_TABLE  AS `টেবিল`,
       ACTION_TIMING       AS `কখন`,
       EVENT_MANIPULATION  AS `কোন কাজে`
  FROM information_schema.TRIGGERS
 WHERE TRIGGER_SCHEMA = DATABASE()
 ORDER BY EVENT_OBJECT_TABLE, ACTION_TIMING, EVENT_MANIPULATION;
