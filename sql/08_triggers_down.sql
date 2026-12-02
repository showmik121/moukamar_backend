-- ০৮ (উল্টো) — TRIGGER সরানো (তখন স্প্রে সতর্কতা আর নিরীক্ষার হিসাব বন্ধ হয়ে যায়)

DROP TRIGGER IF EXISTS trg_spray_alert_fanout;
DROP TRIGGER IF EXISTS trg_inspection_disease_notify;
DROP TRIGGER IF EXISTS trg_harvest_before_insert;
DROP TRIGGER IF EXISTS trg_inspection_before_insert;
DROP TRIGGER IF EXISTS trg_queen_before_insert;
DROP TRIGGER IF EXISTS trg_queen_after_insert;
DROP TRIGGER IF EXISTS trg_hive_after_update;
DROP TRIGGER IF EXISTS trg_hive_after_delete;
DROP TRIGGER IF EXISTS trg_harvest_after_update;
DROP TRIGGER IF EXISTS trg_harvest_after_delete;
