"""খামারি ও কৃষকের ঘরগুলো users টেবিলে ফেরত আনা।

farmer_profiles আর cropper_profiles ছিল users-এর 1:1 টেবিল — প্রতিটা
ব্যবহারকারীর সর্বোচ্চ একটা সারি। আলাদা টেবিলে রাখায় কোনো লাভ ছিল না,
শুধু প্রতিটা পড়ায় একটা বাড়তি JOIN। ধাপগুলো:
  ১. users-এ নতুন কলাম (farm_name, farm_type, experience_years, rating, main_crop)
  ২. পুরনো profile টেবিল থেকে মান কপি — main_crop-এ crops টেবিলের id-র
     বদলে ফসলের নাম
  ৩. profile টেবিল দুটো মোছা

dbschema-র 0012_teardown আগে চলে — সে CHECK, ভিউ আর trigger সরিয়ে দেয়,
নাহলে পুরনো টেবিলের উপর বসানো সেগুলো টেবিল মোছায় বাধা দিত।
"""

from django.db import migrations, models


def copy_profiles_to_users(apps, schema_editor):
    User = apps.get_model('accounts', 'User')
    FarmerProfile = apps.get_model('accounts', 'FarmerProfile')
    CropperProfile = apps.get_model('accounts', 'CropperProfile')

    for profile in FarmerProfile.objects.all():
        User.objects.filter(pk=profile.user_id).update(
            farm_name=profile.farm_name,
            farm_type=profile.farm_type,
            experience_years=profile.experience_years,
            rating=profile.rating,
        )

    # ফসলের id নয়, নাম — crops টেবিল reference/0002-এ মোছা হবে
    for profile in CropperProfile.objects.select_related('main_crop'):
        if profile.main_crop_id:
            User.objects.filter(pk=profile.user_id).update(
                main_crop=profile.main_crop.name.strip()[:60])


def copy_users_to_profiles(apps, schema_editor):
    """উল্টো দিক — users-এর ঘর থেকে আবার profile সারি বানানো।"""
    User = apps.get_model('accounts', 'User')
    FarmerProfile = apps.get_model('accounts', 'FarmerProfile')
    CropperProfile = apps.get_model('accounts', 'CropperProfile')
    Crop = apps.get_model('reference', 'Crop')

    for user in User.objects.filter(role='farmer'):
        FarmerProfile.objects.update_or_create(
            user_id=user.pk,
            defaults={'farm_name': user.farm_name, 'farm_type': user.farm_type,
                      'experience_years': user.experience_years, 'rating': user.rating})

    for user in User.objects.filter(role='cropper'):
        name = (user.main_crop or '').strip()[:50]
        crop = Crop.objects.get_or_create(name=name)[0] if name else None
        CropperProfile.objects.update_or_create(user_id=user.pk, defaults={'main_crop': crop})


class Migration(migrations.Migration):

    dependencies = [
        ('accounts', '0001_initial'),
        ('reference', '0001_initial'),
        ('dbschema', '0012_teardown'),
    ]

    operations = [
        migrations.AddField(
            model_name='user',
            name='farm_name',
            field=models.CharField(blank=True, max_length=120, verbose_name='খামারের নাম'),
        ),
        migrations.AddField(
            model_name='user',
            name='farm_type',
            field=models.CharField(choices=[('স্থায়ী', 'স্থায়ী'), ('ভ্রাম্যমাণ', 'ভ্রাম্যমাণ')], default='স্থায়ী', max_length=15, verbose_name='খামারের ধরন'),
        ),
        migrations.AddField(
            model_name='user',
            name='experience_years',
            field=models.PositiveSmallIntegerField(default=0, verbose_name='অভিজ্ঞতা (বছর)'),
        ),
        migrations.AddField(
            model_name='user',
            name='rating',
            field=models.DecimalField(decimal_places=1, default=0, max_digits=2, verbose_name='রেটিং'),
        ),
        migrations.AddField(
            model_name='user',
            name='main_crop',
            field=models.CharField(blank=True, default='', max_length=60, verbose_name='প্রধান ফসল'),
        ),
        migrations.RunPython(copy_profiles_to_users, copy_users_to_profiles),
        migrations.DeleteModel(
            name='CropperProfile',
        ),
        migrations.DeleteModel(
            name='FarmerProfile',
        ),
    ]
