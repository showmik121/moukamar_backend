from rest_framework import serializers

from .models import Disease, DiseaseStep, Flora


class DiseaseSerializer(serializers.ModelSerializer):
    """frontend-এর data.js যে আকারে রোগ আশা করে, হুবহু সেই আকার।

    signs / prevent / treat আগে ডাটাবেজে JSON string হিসেবে পড়ে থাকত।
    এখন disease_steps টেবিল থেকে ক্রম মেনে তালিকা বানানো হয় — ডাটাবেজ
    normalized, অথচ অ্যাপের কোড বদলাতে হচ্ছে না।

    `symptoms` এখন লক্ষণের লেখা (যেমন "ডানা কোঁকড়ানো") — আগে symptoms
    টেবিলের কোড ('s1') পাঠানো হতো। লক্ষণও এখন disease_steps-এর
    kind='symptom' সারি।
    """

    id = serializers.CharField(source='code')
    symptoms = serializers.SerializerMethodField()
    signs = serializers.SerializerMethodField()
    prevent = serializers.SerializerMethodField()
    treat = serializers.SerializerMethodField()

    class Meta:
        model = Disease
        fields = ['id', 'name', 'kind', 'risk', 'cause', 'spread',
                  'symptoms', 'signs', 'prevent', 'treat']

    # prefetch করা steps থেকে — Meta.ordering-এ (kind, step_no) ক্রম আছে
    def _steps(self, obj, kind):
        return [s.text for s in obj.steps.all() if s.kind == kind]

    def get_symptoms(self, obj):
        return self._steps(obj, 'symptom')

    def get_signs(self, obj):
        return self._steps(obj, 'sign')

    def get_prevent(self, obj):
        return self._steps(obj, 'prevent')

    def get_treat(self, obj):
        return self._steps(obj, 'treat')


class FloraSerializer(serializers.ModelSerializer):
    """`months` — bloom_from থেকে bloom_to পর্যন্ত (ডিসেম্বর পার হলে ঘুরে), ছোট থেকে বড় ক্রমে।"""

    where = serializers.CharField(source='where_found')
    months = serializers.SerializerMethodField()
    dearth = serializers.BooleanField(source='is_dearth')

    class Meta:
        model = Flora
        fields = ['id', 'name', 'where', 'months', 'dearth']

    def get_months(self, obj):
        return obj.months


class DiseaseStepSerializer(serializers.ModelSerializer):
    class Meta:
        model = DiseaseStep
        fields = ['id', 'disease', 'kind', 'step_no', 'text']
