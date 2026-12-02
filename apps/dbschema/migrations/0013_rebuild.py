"""নতুন ১৫ টেবিলের জন্য হাতে লেখা SQL আবার বসানো।

0012_teardown পুরনো CHECK, index, view, function, procedure, trigger আর
event সরিয়েছিল; তারপর app migration গুলো টেবিল কমিয়ে ৩০ থেকে ১৫
করেছে। এখন sql/-এর নতুন ফাইলগুলো চলে — নতুন কলাম আর টেবিল ধরে লেখা:
  • CHECK — farmer_profiles-এর নিয়ম users-এ, ফুলের মাস ১–১২,
    hive_events-এ 'edit'/'delete'
  • FOREIGN KEY — hive_events.hive_id এখন SET NULL (বাক্স মুছলেও
    তার ইতিহাস ও 'মোছা হলো' সারি থাকে)
  • view, function, procedure, event — months, bee_species, crops,
    farm_flora, symptoms ছাড়াই
  • trigger — নিরীক্ষার হিসাব audit_log-এর বদলে hive_events-এ
  • GRANT — audit_log-এর ব্যতিক্রম উঠে গেল

উল্টো দিকে প্রতিটা ফাইলের *_down.sql চলে, Django নিজেই উল্টো ক্রমে।
"""

from django.db import migrations

from apps.dbschema.sqlfiles import sql_file_operation


class Migration(migrations.Migration):

    dependencies = [
        ('dbschema', '0012_teardown'),
        ('accounts', '0002_profile_columns_on_users'),
        ('farms', '0002_fold_species_flora_audit'),
        ('alerts', '0002_crop_text'),
        ('reference', '0002_fold_lookup_tables'),
        ('community', '0002_remove_forum'),
        ('trust', '0002_remove_audit_log'),
    ]

    operations = [
        sql_file_operation('02_constraints.sql', '02_constraints_down.sql'),
        sql_file_operation('03_indexes.sql', '03_indexes_down.sql'),
        sql_file_operation('04_fk_actions.sql', '04_fk_actions_down.sql'),
        sql_file_operation('05_views.sql', '05_views_down.sql'),
        sql_file_operation('06_functions.sql', '06_functions_down.sql'),
        sql_file_operation('07_procedures.sql', '07_procedures_down.sql'),
        sql_file_operation('08_triggers.sql', '08_triggers_down.sql'),
        sql_file_operation('09_events.sql', '09_events_down.sql'),
        sql_file_operation('11_users_grants.sql', '11_users_grants_down.sql'),
    ]
