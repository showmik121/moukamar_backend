"""sql/07_procedures.sql — ৬টা stored PROCEDURE।

transaction, SIGNAL, EXIT HANDLER, CURSOR, SAVEPOINT আর OUT প্যারামিটার —
সবগুলোই আসল কাজে ব্যবহার হয়েছে, দেখানোর জন্য আলাদা করে নয়।

এখন এটা sql/legacy/-এর হিমায়িত কপি পড়ে (পুরনো ৩০ টেবিলের জন্য লেখা), নতুন ১৫ টেবিলের SQL চালায় 0013_rebuild।
"""

from django.db import migrations

from apps.dbschema.sqlfiles import sql_file_operation


class Migration(migrations.Migration):

    dependencies = [
        ('dbschema', '0005_functions'),
    ]

    operations = [
        sql_file_operation('legacy/07_procedures.sql', 'legacy/07_procedures_down.sql'),
    ]
