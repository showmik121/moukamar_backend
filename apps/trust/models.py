# এই app-এর আর কোনো model নেই।
#
# আগে এখানে AuditLog (audit_log টেবিল) ছিল। নিরীক্ষার হিসাব এখন
# hive_events টেবিলে (apps/farms/models.py-এর HiveEvent, kind='edit' /
# 'delete') — sql/08_triggers.sql-এর trigger গুলো সেখানে লেখে।
#
# app-টা INSTALLED_APPS-এ রাখা হয়েছে দুটো কারণে:
#   • middleware.py প্রতিটা request-এ @app_user_id বসায়, trigger সেটা পড়ে
#   • apps/dbschema-এর 0001 migration trust-এর 0001_initial-এর উপর নির্ভর করে
