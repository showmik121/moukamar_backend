"""sql/09_events.sql — ৩টা scheduled EVENT।

এখন এটা sql/legacy/-এর হিমায়িত কপি পড়ে (পুরনো ৩০ টেবিলের জন্য লেখা), নতুন ১৫ টেবিলের SQL চালায় 0013_rebuild।
"""

from django.db import migrations

from apps.dbschema.sqlfiles import sql_file_operation


class Migration(migrations.Migration):

    dependencies = [
        ('dbschema', '0007_triggers'),
    ]

    operations = [
        sql_file_operation('legacy/09_events.sql', 'legacy/09_events_down.sql'),
    ]
