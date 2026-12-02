"""sql/03_indexes.sql — FULLTEXT, covering ও composite index।

এখন এটা sql/legacy/-এর হিমায়িত কপি পড়ে (পুরনো ৩০ টেবিলের জন্য লেখা), নতুন ১৫ টেবিলের SQL চালায় 0013_rebuild।
"""

from django.db import migrations

from apps.dbschema.sqlfiles import sql_file_operation


class Migration(migrations.Migration):

    dependencies = [
        ('dbschema', '0001_constraints'),
    ]

    operations = [
        sql_file_operation('legacy/03_indexes.sql', 'legacy/03_indexes_down.sql'),
    ]
