"""lookup টেবিলগুলো ভাঁজ করে সরানো: months, crops, bee_species, symptoms।

  ১. flora_blooms (ফুল ↔ মাস M:N) → flora.bloom_from / bloom_to।
     প্রতিটা ফুলের মাসগুলো পরপর, তবে ডিসেম্বর পার হয়ে ঘুরতে পারে —
     যেমন সরিষা {১২, ১, ২} → bloom_from = ১২, bloom_to = ২।
  ২. disease_symptoms (রোগ ↔ লক্ষণ M:N) → disease_steps-এর kind='symptom'
     সারি; প্রতিটা রোগে লক্ষণের কোডের ক্রমে (s1, s2, … s10) step_no ১, ২, …
  ৩. months, crops, bee_species, symptoms টেবিল মোছা। crops আর
     bee_species-এর নাম আগেই users / spray_alerts / hives-এ কপি হয়ে গেছে
     (accounts/0002, alerts/0002, farms/0002) — তাই এই migration ওগুলোর পরে।
"""

import re

import django.core.validators
from django.db import migrations, models

from apps.reference.constants import BEE_SPECIES, CROPS, MONTHS


# ---------------------------------------------------------------------
# ১. ফোটার মাস
# ---------------------------------------------------------------------

def _bloom_span(months):
    """মাসের সেট → (শুরু, শেষ)। বছর ঘুরে আসাও ধরা হয়।

    মাসগুলোকে একটা ঘড়ির মতো সাজিয়ে সবচেয়ে বড় ফাঁকটা খোঁজা হয় — ফাঁকের
    পরের মাস শুরু, আগের মাস শেষ। মাসগুলো পরপর হলে এটাই হুবহু সীমা;
    (ভুল করে) পরপর না হলে সবচেয়ে ছোট যে সীমায় সব মাস আঁটে।
    """
    months = sorted({m for m in months if 1 <= m <= 12})
    if not months:
        return None
    if len(months) == 12:
        return 1, 12
    best = None
    for i, month in enumerate(months):
        nxt = months[(i + 1) % len(months)]
        gap = (nxt - month) % 12 or 12
        if best is None or gap > best[0]:
            best = (gap, month, nxt)
    _, end, start = best
    return start, end


def _span_months(bloom_from, bloom_to):
    if bloom_from <= bloom_to:
        return list(range(bloom_from, bloom_to + 1))
    return list(range(bloom_from, 13)) + list(range(1, bloom_to + 1))


def blooms_to_range(apps, schema_editor):
    Flora = apps.get_model('reference', 'Flora')

    for flora in Flora.objects.prefetch_related('blooms'):
        span = _bloom_span(m.month_no for m in flora.blooms.all())
        if span:
            Flora.objects.filter(pk=flora.pk).update(bloom_from=span[0], bloom_to=span[1])


def range_to_blooms(apps, schema_editor):
    """উল্টো দিক — শুরু/শেষ মাস থেকে আবার flora_blooms-এর সারি।"""
    Flora = apps.get_model('reference', 'Flora')

    for flora in Flora.objects.filter(bloom_from__isnull=False, bloom_to__isnull=False):
        flora.blooms.set(_span_months(flora.bloom_from, flora.bloom_to))


# ---------------------------------------------------------------------
# ২. লক্ষণ
# ---------------------------------------------------------------------

def _code_order(code):
    """'s2' < 's10' — লেখার ক্রমে নয়, সংখ্যার ক্রমে সাজানোর চাবি।"""
    return [int(part) if part.isdigit() else part for part in re.split(r'(\d+)', code or '')]


def symptoms_to_steps(apps, schema_editor):
    Disease = apps.get_model('reference', 'Disease')
    DiseaseStep = apps.get_model('reference', 'DiseaseStep')

    new_steps = []
    for disease in Disease.objects.prefetch_related('symptoms').order_by('code'):
        # আগে থেকে 'symptom' সারি থাকার কথা নয়; থাকলে সেগুলোর পরে বসানো
        existing = list(DiseaseStep.objects.filter(disease=disease, kind='symptom')
                        .values_list('step_no', 'text'))
        seen = {text for _, text in existing}
        step_no = max((no for no, _ in existing), default=0)

        for symptom in sorted(disease.symptoms.all(), key=lambda s: _code_order(s.code)):
            text = symptom.name.strip()[:300]
            if not text or text in seen:
                continue
            seen.add(text)
            step_no += 1
            new_steps.append(DiseaseStep(disease=disease, kind='symptom',
                                         step_no=step_no, text=text))

    DiseaseStep.objects.bulk_create(new_steps)


def steps_to_symptoms(apps, schema_editor):
    """উল্টো দিক — 'symptom' সারি থেকে আবার symptoms আর disease_symptoms।"""
    Disease = apps.get_model('reference', 'Disease')
    DiseaseStep = apps.get_model('reference', 'DiseaseStep')
    Symptom = apps.get_model('reference', 'Symptom')
    Link = Disease.symptoms.through

    steps = DiseaseStep.objects.filter(kind='symptom').order_by('disease_id', 'step_no')
    by_text = {}
    next_no = 0
    for step in steps:
        name = step.text[:120]
        symptom = by_text.get(name) or Symptom.objects.filter(name=name).first()
        if symptom is None:
            next_no += 1
            while Symptom.objects.filter(code=f's{next_no}').exists():
                next_no += 1
            symptom = Symptom.objects.create(code=f's{next_no}', name=name)
        by_text[name] = symptom
        Link.objects.get_or_create(disease_id=step.disease_id, symptom_id=symptom.pk)
    steps.delete()


# ---------------------------------------------------------------------
# ৩. উল্টো দিকে মোছা lookup টেবিল আবার ভরা
# ---------------------------------------------------------------------

def reseed_lookups(apps, schema_editor):
    """শুধু উল্টো দিকে চলে — DeleteModel উল্টালে টেবিলগুলো খালি তৈরি হয়।"""
    Month = apps.get_model('reference', 'Month')
    Crop = apps.get_model('reference', 'Crop')
    BeeSpecies = apps.get_model('reference', 'BeeSpecies')

    for month_no, name_bn in MONTHS:
        Month.objects.update_or_create(month_no=month_no, defaults={'name_bn': name_bn})
    for name in CROPS:
        Crop.objects.get_or_create(name=name)
    for row in BEE_SPECIES:
        BeeSpecies.objects.update_or_create(
            name=row['name'], defaults={'sci_name': row['sci_name'], 'note': row['note']})


class Migration(migrations.Migration):

    dependencies = [
        ('reference', '0001_initial'),
        ('accounts', '0002_profile_columns_on_users'),
        ('farms', '0002_fold_species_flora_audit'),
        ('alerts', '0002_crop_text'),
        ('dbschema', '0012_teardown'),
    ]

    operations = [
        migrations.AddField(
            model_name='flora',
            name='bloom_from',
            field=models.PositiveSmallIntegerField(blank=True, null=True, validators=[django.core.validators.MinValueValidator(1), django.core.validators.MaxValueValidator(12)], verbose_name='ফোটা শুরুর মাস'),
        ),
        migrations.AddField(
            model_name='flora',
            name='bloom_to',
            field=models.PositiveSmallIntegerField(blank=True, null=True, validators=[django.core.validators.MinValueValidator(1), django.core.validators.MaxValueValidator(12)], verbose_name='ফোটা শেষের মাস'),
        ),
        migrations.AlterField(
            model_name='diseasestep',
            name='kind',
            field=models.CharField(choices=[('symptom', 'লক্ষণ'), ('sign', 'লক্ষণের বর্ণনা'), ('prevent', 'প্রতিরোধ'), ('treat', 'চিকিৎসা')], max_length=10, verbose_name='ধরন'),
        ),
        migrations.RunPython(blooms_to_range, range_to_blooms),
        migrations.RunPython(symptoms_to_steps, steps_to_symptoms),
        migrations.RunPython(migrations.RunPython.noop, reseed_lookups),
        migrations.RemoveField(
            model_name='flora',
            name='blooms',
        ),
        migrations.RemoveField(
            model_name='disease',
            name='symptoms',
        ),
        migrations.DeleteModel(
            name='Month',
        ),
        migrations.DeleteModel(
            name='Symptom',
        ),
        migrations.DeleteModel(
            name='Crop',
        ),
        migrations.DeleteModel(
            name='BeeSpecies',
        ),
    ]
