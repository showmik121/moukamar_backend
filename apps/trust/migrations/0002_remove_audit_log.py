"""audit_log টেবিল মোছা।

নিরীক্ষার হিসাব এখন hive_events-এ (kind='edit' / 'delete')। পুরনো সারিগুলো
farms/0002_fold_species_flora_audit আগেই সেখানে কপি করে — তাই এই migration
ওটার পরে চলে।
"""

from django.db import migrations


class Migration(migrations.Migration):

    dependencies = [
        ('trust', '0001_initial'),
        ('farms', '0002_fold_species_flora_audit'),
        ('dbschema', '0012_teardown'),
    ]

    operations = [
        migrations.DeleteModel(
            name='AuditLog',
        ),
    ]
