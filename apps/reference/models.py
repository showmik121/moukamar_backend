from django.core.validators import MaxValueValidator, MinValueValidator
from django.db import models

# months, crops, bee_species আর symptoms টেবিল সরিয়ে দেওয়া হয়েছে:
#   • মাস (১২টা) আর মৌমাছির প্রজাতি (৪টা) কখনো বদলায় না — এগুলো এখন
#     apps/reference/constants.py-এর তালিকা।
#   • ফসল আর প্রজাতি এখন সরাসরি নাম হিসেবে spray_alerts.crop,
#     users.main_crop ও hives.species কলামে লেখা থাকে।
#   • রোগের লক্ষণ এখন disease_steps-এর kind='symptom' সারি।


def bloom_months(bloom_from, bloom_to):
    """ফোটার শুরু ও শেষ মাস থেকে মাসের তালিকা, ছোট থেকে বড় ক্রমে।

    শুরু > শেষ মানে ডিসেম্বর পার হয়ে ঘুরে আসা — যেমন ১২ → ২ মানে
    ডিসেম্বর, জানুয়ারি, ফেব্রুয়ারি → [1, 2, 12]। কোনো একটা খালি থাকলে
    খালি তালিকা।
    """
    if not bloom_from or not bloom_to:
        return []
    if bloom_from <= bloom_to:
        return list(range(bloom_from, bloom_to + 1))
    return sorted(list(range(bloom_from, 13)) + list(range(1, bloom_to + 1)))


class Flora(models.Model):
    """flora — মধুর উৎস ফুল।

    আগে `months` কলামে "[12,1,2]" string থাকত (1NF ভাঙত), তারপর
    flora_blooms junction দিয়ে months টেবিলের সাথে M:N ছিল। প্রতিটা ফুলের
    মাসগুলো পরপর থাকে, তাই শুরু আর শেষ মাস দুটো কলামই যথেষ্ট —
    bloom_from > bloom_to মানে বছর ঘুরে আসা (১২ → ২ = ডিসেম্বর–ফেব্রুয়ারি)।

    নাম দিয়ে নতুন ফুল যোগ হলে মাস জানা না-ও থাকতে পারে, তাই দুটোই NULL হতে পারে।
    """

    name = models.CharField(max_length=80, unique=True, verbose_name='ফুল')
    where_found = models.CharField(max_length=200, blank=True, verbose_name='কোথায়')
    is_dearth = models.BooleanField(default=False, verbose_name='ফুল কম মৌসুম')
    bloom_from = models.PositiveSmallIntegerField(
        null=True, blank=True, validators=[MinValueValidator(1), MaxValueValidator(12)],
        verbose_name='ফোটা শুরুর মাস')
    bloom_to = models.PositiveSmallIntegerField(
        null=True, blank=True, validators=[MinValueValidator(1), MaxValueValidator(12)],
        verbose_name='ফোটা শেষের মাস')

    class Meta:
        db_table = 'flora'
        ordering = ['name']
        verbose_name = 'ফুল'
        verbose_name_plural = 'ফুল'

    def __str__(self):
        return self.name

    @property
    def months(self):
        return bloom_months(self.bloom_from, self.bloom_to)


class Disease(models.Model):
    """diseases — রোগ ও শত্রু।

    আগে signs/prevent/treat তিনটা TEXT কলামে JSON string ছিল (1NF ভাঙত)।
    এখন লক্ষণ, লক্ষণের বর্ণনা, প্রতিরোধ আর চিকিৎসা — সবই disease_steps
    টেবিলে, ধরন (kind) আর ক্রম সহ। আগে লক্ষণের জন্য আলাদা symptoms আর
    disease_symptoms টেবিল ছিল; এখন সেগুলো kind='symptom' সারি।
    """

    RISK = [('high', 'বেশি'), ('mid', 'মাঝারি'), ('low', 'কম')]

    code = models.CharField(max_length=20, unique=True, verbose_name='কোড')
    name = models.CharField(max_length=100, verbose_name='নাম')
    kind = models.CharField(max_length=50, verbose_name='ধরন')
    risk = models.CharField(max_length=5, choices=RISK, verbose_name='ঝুঁকি')
    cause = models.TextField(blank=True, verbose_name='কারণ')
    spread = models.TextField(blank=True, verbose_name='কীভাবে ছড়ায়')

    class Meta:
        db_table = 'diseases'
        ordering = ['name']
        indexes = [models.Index(fields=['risk'], name='ix_disease_risk')]
        verbose_name = 'রোগ'
        verbose_name_plural = 'রোগ'

    def __str__(self):
        return self.name


class DiseaseStep(models.Model):
    """disease_steps — রোগের লক্ষণ, লক্ষণের বর্ণনা, প্রতিরোধ ও চিকিৎসা, ক্রম মেনে।

    kind='symptom' — ছোট লক্ষণ (যেমন "ডানা কোঁকড়ানো"), diseases.html-এ
    এগুলো বাছলে রোগ ফিল্টার হয়। আগে এগুলো symptoms টেবিলে ছিল।
    """

    KIND = [('symptom', 'লক্ষণ'), ('sign', 'লক্ষণের বর্ণনা'),
            ('prevent', 'প্রতিরোধ'), ('treat', 'চিকিৎসা')]

    disease = models.ForeignKey(Disease, on_delete=models.CASCADE,
                                related_name='steps', verbose_name='রোগ')
    kind = models.CharField(max_length=10, choices=KIND, verbose_name='ধরন')
    step_no = models.PositiveSmallIntegerField(verbose_name='ক্রম')
    text = models.CharField(max_length=300, verbose_name='লেখা')

    class Meta:
        db_table = 'disease_steps'
        ordering = ['disease', 'kind', 'step_no']
        constraints = [
            models.UniqueConstraint(fields=['disease', 'kind', 'step_no'], name='uq_disease_step_order'),
        ]
        verbose_name = 'রোগের ধাপ'
        verbose_name_plural = 'রোগের ধাপ'

    def __str__(self):
        return f'{self.disease.name} — {self.get_kind_display()} {self.step_no}'
