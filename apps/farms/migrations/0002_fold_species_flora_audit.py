"""বাক্সের প্রজাতি নাম হিসেবে, নিরীক্ষার হিসাব hive_events-এ, farm_flora বাদ।

তিনটা কাজ:
  ১. hives.species_id (bee_species-এর id) → hives.species (প্রজাতির নাম)।
     আগে একটা অস্থায়ী কলামে নাম কপি, তারপর FK সরিয়ে কলামের নাম বদল —
     শেষে কলামটা `species` varchar(60) NOT NULL।
  ২. hive_events এখন নিরীক্ষার হিসাবও রাখে: hive NULL হতে পারে
     (মোছা বাক্সের 'delete' সারি থেকে যায়), আর kind-এ 'edit' / 'delete'।
     পুরনো audit_log-এর সারিগুলো এখানে কপি হয় (trust/0002 টেবিলটা মোছে)।
  ৩. farm_flora junction বাদ — খামারের ফুল এখন harvests থেকে হিসেব হয়।
     (হাতে লেখা পুরনো তালিকাটা আর রাখা হয় না।)
"""

import json

from django.db import migrations, models
import django.db.models.deletion


# ---------------------------------------------------------------------
# ১. প্রজাতি
# ---------------------------------------------------------------------

def copy_species_names(apps, schema_editor):
    Hive = apps.get_model('farms', 'Hive')
    BeeSpecies = apps.get_model('reference', 'BeeSpecies')

    for species_id, name in BeeSpecies.objects.values_list('id', 'name'):
        Hive.objects.filter(species_id=species_id).update(species_name=name.strip()[:60])


def restore_species_fk(apps, schema_editor):
    """উল্টো দিক — নাম থেকে আবার bee_species-এর সারি খুঁজে (বা বানিয়ে) id বসানো।"""
    Hive = apps.get_model('farms', 'Hive')
    BeeSpecies = apps.get_model('reference', 'BeeSpecies')

    for name in Hive.objects.values_list('species_name', flat=True).distinct():
        species = BeeSpecies.objects.get_or_create(name=(name or '').strip() or 'অজানা')[0]
        Hive.objects.filter(species_name=name).update(species_id=species.pk)


# ---------------------------------------------------------------------
# ২. audit_log → hive_events
# ---------------------------------------------------------------------

HIVE_LABELS = {'code': 'কোড', 'farm_id': 'খামার', 'state': 'অবস্থা', 'frames': 'ফ্রেম',
               'filled': 'ভরা ফ্রেম', 'species_id': 'প্রজাতি'}
HARVEST_LABELS = {'hive_id': 'বাক্স', 'date': 'তারিখ', 'kg': 'কেজি', 'moisture': 'আর্দ্রতা'}
ACTION_WORD = {'UPDATE': 'বদল', 'DELETE': 'মোছা হয়েছে', 'INSERT': 'যোগ'}


def _as_dict(value):
    """JSON কলামের মান — dict না হলে (string বা NULL) খালি dict।"""
    if isinstance(value, str):
        try:
            value = json.loads(value)
        except ValueError:
            return {}
    return value if isinstance(value, dict) else {}


def _as_int(value):
    try:
        return int(value)
    except (TypeError, ValueError):
        return None


def copy_audit_log(apps, schema_editor):
    """audit_log-এর প্রতিটা সারি → hive_events-এ একটা 'edit' / 'delete' সারি।

    • UPDATE → 'edit', DELETE → 'delete' (INSERT trigger কখনো লেখেনি;
      থাকলে 'edit' ধরা হয়, যাতে অ্যাপের ইতিহাসে না আসে)
    • hives-এর সারি: hive = row_pk, যদি বাক্সটা এখনো থাকে; নাহলে NULL
    • harvests-এর সারি: hive = JSON-এর hive_id, যদি বাক্সটা থাকে
    • note — JSON থেকে ছোট বাংলা লেখা (৩০০ অক্ষরের মধ্যে)
    • event_date আর created_at — changed_at থেকে
    """
    AuditLog = apps.get_model('trust', 'AuditLog')
    HiveEvent = apps.get_model('farms', 'HiveEvent')
    Hive = apps.get_model('farms', 'Hive')
    Farm = apps.get_model('farms', 'Farm')
    BeeSpecies = apps.get_model('reference', 'BeeSpecies')

    hive_codes = dict(Hive.objects.values_list('id', 'code'))
    farm_names = dict(Farm.objects.values_list('id', 'name'))
    species_names = dict(BeeSpecies.objects.values_list('id', 'name'))

    def show(key, value):
        if value is None or value == '':
            return '—'
        if key == 'farm_id':
            return farm_names.get(_as_int(value), f'#{value}')
        if key == 'species_id':
            return species_names.get(_as_int(value), f'#{value}')
        if key == 'hive_id':
            return hive_codes.get(_as_int(value), f'#{value}')
        return str(value)

    # পুরো তালিকা আগে পড়ে নেওয়া — পড়তে পড়তে একই connection-এ লেখা হয় না
    for row in list(AuditLog.objects.order_by('id')):
        old = _as_dict(row.old_data)
        new = _as_dict(row.new_data)
        action = (row.action or '').upper()

        if row.table_name == 'hives':
            labels = HIVE_LABELS
            hive_id = _as_int(row.row_pk)
            subject = f"বাক্স {old.get('code') or new.get('code') or f'#{row.row_pk}'}"
        elif row.table_name == 'harvests':
            labels = HARVEST_LABELS
            hive_id = _as_int(old.get('hive_id') or new.get('hive_id'))
            subject = f'মধু সংগ্রহ #{row.row_pk}'
        else:
            labels = {}
            hive_id = None
            subject = f'{row.table_name} #{row.row_pk}'

        if hive_id not in hive_codes:
            hive_id = None

        word = ACTION_WORD.get(action, action.lower() or 'বদল')
        if action == 'UPDATE':
            parts = [f'{labels.get(k, k)}: {show(k, old.get(k))} → {show(k, new.get(k))}'
                     for k in list(old) + [k for k in new if k not in old]
                     if old.get(k) != new.get(k)]
        else:
            data = old if action == 'DELETE' else new
            parts = [f'{labels.get(k, k)} {show(k, v)}' for k, v in data.items()]
        note = f'{subject} {word}' + (f' — {", ".join(parts)}' if parts else '')
        if len(note) > 300:
            note = note[:299] + '…'

        # changed_at trigger-এর NOW() থেকে এসেছিল — procedure-এর লেখা
        # ঘটনার created_at-ও তাই। Django দুটোকে একইভাবে পড়ে, তাই মানটা
        # হুবহু বসানো হয়; তারিখও ওই একই মান থেকে (trigger-এর CURDATE()-র মতো)
        changed_at = row.changed_at
        event = HiveEvent.objects.create(
            hive_id=hive_id,
            actor_id=row.actor_id,
            event_date=changed_at.date(),
            kind='delete' if action == 'DELETE' else 'edit',
            note=note,
        )
        # created_at-এ auto_now_add আছে, তাই create-এর পরে আলাদা করে বসানো
        HiveEvent.objects.filter(pk=event.pk).update(created_at=changed_at)


def remove_audit_events(apps, schema_editor):
    """উল্টো দিক — নিরীক্ষার সারিগুলো সরানো, যাতে hive আবার NOT NULL হতে পারে।

    audit_log-এ ফেরত লেখা হয় না (JSON-এর পুরো মান note-এ নেই)।
    """
    HiveEvent = apps.get_model('farms', 'HiveEvent')
    HiveEvent.objects.filter(kind__in=('edit', 'delete')).delete()


class Migration(migrations.Migration):

    dependencies = [
        ('farms', '0001_initial'),
        ('reference', '0001_initial'),
        ('trust', '0001_initial'),
        ('accounts', '0002_profile_columns_on_users'),
        ('dbschema', '0012_teardown'),
    ]

    operations = [
        # ---- ১. প্রজাতি: FK → নাম ----
        migrations.AddField(
            model_name='hive',
            name='species_name',
            field=models.CharField(default='', max_length=60, verbose_name='প্রজাতি'),
            preserve_default=False,
        ),
        # NULL হতে দেওয়া — শুধু উল্টো দিকে (migrate back) নাম থেকে id
        # বসানোর আগে কলামটা ফাঁকা অবস্থায় যোগ করা যায় যেন
        migrations.AlterField(
            model_name='hive',
            name='species',
            field=models.ForeignKey(null=True, on_delete=django.db.models.deletion.PROTECT, related_name='hives', to='reference.beespecies', verbose_name='প্রজাতি'),
        ),
        migrations.RunPython(copy_species_names, restore_species_fk),
        migrations.RemoveField(
            model_name='hive',
            name='species',
        ),
        migrations.RenameField(
            model_name='hive',
            old_name='species_name',
            new_name='species',
        ),

        # ---- ২. hive_events-এ নিরীক্ষার হিসাব ----
        migrations.AlterField(
            model_name='hiveevent',
            name='hive',
            field=models.ForeignKey(blank=True, null=True, on_delete=django.db.models.deletion.SET_NULL, related_name='events', to='farms.hive', verbose_name='বাক্স'),
        ),
        migrations.AlterField(
            model_name='hiveevent',
            name='kind',
            field=models.CharField(choices=[('inspect', 'পরিদর্শন'), ('harvest', 'মধু সংগ্রহ'), ('queen', 'রানী'), ('move', 'স্থান বদল'), ('disease', 'রোগ'), ('other', 'অন্যান্য'), ('edit', 'বদল'), ('delete', 'মোছা')], max_length=10, verbose_name='ধরন'),
        ),
        migrations.RunPython(copy_audit_log, remove_audit_events),

        # ---- ৩. farm_flora বাদ ----
        migrations.RemoveField(
            model_name='farm',
            name='flora',
        ),
    ]
