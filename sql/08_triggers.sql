-- ০৮ — TRIGGER (১০টা, চার ভাগে: ক থেকে ঘ) | দেখুন: queries\05_triggers.sql

DELIMITER $$

-- ক. আপনা থেকে হওয়া কাজ

-- ১. স্প্রে নোটিশ → ওই উপজেলার সব খামারিকে সতর্কতা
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


-- ২. বেশি ঝুঁকির রোগ পাওয়া গেলে মালিককে জানানো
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


-- খ. যে যাচাই CHECK constraint দিয়ে করা যায় না

-- ৩. ভবিষ্যতের তারিখে মধু সংগ্রহ নয়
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


-- ৪. পরিদর্শন — ভবিষ্যতের তারিখ নয়, আর ভরা ফ্রেম বাক্সের বেশি নয়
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


-- ৫. এক বাক্সে একসাথে দুজন চলতি রানী নয়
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


-- গ. অবস্থা মিলিয়ে রাখা

-- ৬. রানীহীন বাক্সে রানী বসলে অবস্থা আর "রানীহীন" থাকবে না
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


-- ঘ. নিরীক্ষা — কে কোন বাক্স বা মধুর হিসাব কখন বদলাল, মুছল

-- ৭ ও ৮. বাক্সের বদল ও মোছা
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
                -- CONCAT_WS NULL বাদ দেয়, তাই শুধু বদলানো ঘরগুলো লাইনে আসে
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


-- ৯ ও ১০. মধু সংগ্রহের বদল ও মোছা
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

    -- বাক্স না থাকলে hive_id NULL, নাহলে FOREIGN KEY ভাঙত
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
