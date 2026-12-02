"""spray_alerts.crop_id (crops টেবিলের id) → spray_alerts.crop (ফসলের নাম)।

একটা অস্থায়ী কলামে নাম কপি, তারপর FK সরিয়ে কলামের নাম বদল — শেষে
কলামটা `crop` varchar(60) NOT NULL। crops টেবিল reference/0002-এ মোছা হয়।
"""

from django.db import migrations, models
import django.db.models.deletion


def copy_crop_names(apps, schema_editor):
    SprayAlert = apps.get_model('alerts', 'SprayAlert')
    Crop = apps.get_model('reference', 'Crop')

    for crop_id, name in Crop.objects.values_list('id', 'name'):
        SprayAlert.objects.filter(crop_id=crop_id).update(crop_name=name.strip()[:60])


def restore_crop_fk(apps, schema_editor):
    """উল্টো দিক — নাম থেকে আবার crops-এর সারি খুঁজে (বা বানিয়ে) id বসানো।"""
    SprayAlert = apps.get_model('alerts', 'SprayAlert')
    Crop = apps.get_model('reference', 'Crop')

    for name in SprayAlert.objects.values_list('crop_name', flat=True).distinct():
        crop = Crop.objects.get_or_create(name=(name or '').strip()[:50] or 'অজানা')[0]
        SprayAlert.objects.filter(crop_name=name).update(crop_id=crop.pk)


class Migration(migrations.Migration):

    dependencies = [
        ('alerts', '0001_initial'),
        ('reference', '0001_initial'),
        ('dbschema', '0012_teardown'),
    ]

    operations = [
        migrations.AddField(
            model_name='sprayalert',
            name='crop_name',
            field=models.CharField(default='', max_length=60, verbose_name='ফসল'),
            preserve_default=False,
        ),
        # NULL হতে দেওয়া — শুধু উল্টো দিকে (migrate back) নাম থেকে id
        # বসানোর আগে কলামটা ফাঁকা অবস্থায় যোগ করা যায় যেন
        migrations.AlterField(
            model_name='sprayalert',
            name='crop',
            field=models.ForeignKey(null=True, on_delete=django.db.models.deletion.PROTECT, related_name='spray_alerts', to='reference.crop', verbose_name='ফসল'),
        ),
        migrations.RunPython(copy_crop_names, restore_crop_fk),
        migrations.RemoveField(
            model_name='sprayalert',
            name='crop',
        ),
        migrations.RenameField(
            model_name='sprayalert',
            old_name='crop_name',
            new_name='crop',
        ),
    ]
