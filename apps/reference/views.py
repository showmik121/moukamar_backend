from rest_framework import generics
from rest_framework.permissions import AllowAny
from rest_framework.response import Response
from rest_framework.views import APIView

from apps.accounts.models import User
from apps.alerts.models import SprayAlert
from apps.common import bn_date, dict_rows, num, split_list

from .constants import BEE_SPECIES, CROPS, MONTHS
from .models import Disease, DiseaseStep, Flora
from .serializers import DiseaseSerializer, FloraSerializer


class DiseaseList(generics.ListAPIView):
    """GET /api/diseases/ — ৮টা রোগ, লক্ষণ ও ধাপ সহ।

    prefetch_related ছাড়া প্রতিটা রোগের জন্য আলাদা query যেত (N+1)।
    """

    serializer_class = DiseaseSerializer
    permission_classes = [AllowAny]
    queryset = Disease.objects.prefetch_related('steps')


class SymptomList(APIView):
    """GET /api/symptoms/ — frontend-এর SYMPTOMS-এর মতো একটা map।

    আগে {কোড: নাম} ছিল (symptoms টেবিল)। এখন লক্ষণ disease_steps-এর
    kind='symptom' সারি, আলাদা কোড নেই — তাই key আর value দুটোই লক্ষণের
    লেখা: {"ডানা কোঁকড়ানো": "ডানা কোঁকড়ানো", ...}। /api/diseases/-এর
    `symptoms` তালিকাতেও একই লেখা থাকে, তাই মিলিয়ে ফিল্টার করা যায়।
    """

    permission_classes = [AllowAny]

    def get(self, request):
        texts = (DiseaseStep.objects.filter(kind='symptom')
                 .order_by('text').values_list('text', flat=True).distinct())
        return Response({text: text for text in texts})


class FloraList(generics.ListAPIView):
    serializer_class = FloraSerializer
    permission_classes = [AllowAny]
    queryset = Flora.objects.all()


class MonthList(APIView):
    """GET /api/months/ — ১২ মাসের বাংলা নাম (আগে months টেবিল, এখন constants.py)।"""

    permission_classes = [AllowAny]

    def get(self, request):
        return Response([{'month_no': no, 'name_bn': name} for no, name in MONTHS])


class CropList(APIView):
    """GET /api/crops/ — ফসলের তালিকা [{id, name}]।

    crops টেবিল আর নেই — ফসল এখন সরাসরি নাম হিসেবে spray_alerts.crop
    আর users.main_crop-এ থাকে। তালিকা = constants.py-এর CROPS, তারপর
    ব্যবহারকারীরা নিজে লিখেছেন এমন বাকি নামগুলো। id শুধু ক্রমিক নম্বর
    (১, ২, …) — ডাটাবেজের কোনো সারির id নয়।
    """

    permission_classes = [AllowAny]

    def get(self, request):
        # order_by() — model-এর default ক্রম (created_at) DISTINCT-এ ঢুকে না পড়ে
        used = set(SprayAlert.objects.order_by().values_list('crop', flat=True).distinct())
        used |= set(User.objects.exclude(main_crop='').order_by()
                    .values_list('main_crop', flat=True).distinct())
        extra = sorted({name.strip() for name in used if name and name.strip()} - set(CROPS))
        names = list(CROPS) + extra
        return Response([{'id': i, 'name': name} for i, name in enumerate(names, start=1)])


class BeeSpeciesList(APIView):
    """GET /api/bee-species/ — মৌমাছির প্রকার (আগে bee_species টেবিল, এখন constants.py)।

    id ক্রমিক নম্বর (seed-এর ক্রমে); তালিকা আগের মতো নাম ধরে সাজানো।
    বাক্সে প্রজাতি এখন নাম হিসেবে লেখা হয় (hives.species), id দিয়ে নয়।
    """

    permission_classes = [AllowAny]

    def get(self, request):
        rows = [{'id': i, **row} for i, row in enumerate(BEE_SPECIES, start=1)]
        return Response(sorted(rows, key=lambda r: r['name']))


class DiseaseSymptomMatrix(APIView):
    """GET /api/disease-symptoms/ — রোগ ও তার লক্ষণ এক সারিতে।

    `v_disease_symptoms` ভিউ থেকে — disease_steps-এর kind='symptom' সারির
    GROUP_CONCAT করা রূপ। লক্ষণের আলাদা কোড আর নেই (ভিউতে symptom_codes
    কলামও নেই), তাই `symptoms`-এও লক্ষণের লেখা — /api/symptoms/-এর key-র সাথে মেলে।
    """

    permission_classes = [AllowAny]

    def get(self, request):
        rows = dict_rows('SELECT * FROM v_disease_symptoms ORDER BY risk, disease')
        result = []
        for r in rows:
            names = [s.strip() for s in (r['symptom_names'] or '').split('·') if s.strip()]
            result.append({
                'code': r['disease_code'],
                'disease': r['disease'],
                'kind': r['kind'],
                'risk': r['risk'],
                'symptom_count': r['symptom_count'],
                'symptoms': names,
                'symptom_names': names,
                'treat_steps': r['treat_steps'],
                'prevent_steps': r['prevent_steps'],
            })
        return Response(result)


class OutbreakList(APIView):
    """GET /api/outbreaks/ — গত ৩০ দিনে এলাকার রোগ (alerts.html)।

    `v_area_outbreaks` ভিউ রোগ ও উপজেলা ধরে আলাদা সারি দেয়। frontend
    এক রোগের সব এলাকা একসাথে চায়, তাই ভিউয়ের উপরেই আরেকবার GROUP BY।
    """

    permission_classes = [AllowAny]

    SQL = """
        SELECT disease,
               risk,
               GROUP_CONCAT(DISTINCT upazila ORDER BY upazila SEPARATOR ', ') AS places,
               SUM(farms_affected) AS farms,
               MAX(hives_affected) AS hives,
               MAX(last_seen)      AS last_seen,
               MAX(alert)          AS alert
          FROM v_area_outbreaks
         GROUP BY disease, risk
         ORDER BY farms DESC, disease
    """

    def get(self, request):
        return Response([{
            'disease': r['disease'],
            'risk': r['risk'],
            'where': r['places'] or '—',
            'farms': num(r['farms']),
            'hives': num(r['hives']),
            'last_seen': r['last_seen'],
            'alert': bool(r['alert']),
        } for r in dict_rows(self.SQL)])


class FarmerList(APIView):
    """GET /api/farmers/?district=&upazila=&flora= — খামারি তালিকা।

    পুরো জোড়া লাগানোর কাজটা `v_farmer_directory` ভিউ করে — বাক্স গোনা,
    মোট মধু, ফুলের তালিকা (মধু সংগ্রহ থেকে), অবস্থান (খামারের না থাকলে
    জেলার)। আগে এটা Python-এ কয়েকটা query করে করা হতো।

    লগ ইন লাগে — তালিকায় খামারিদের ফোন নম্বর আর খামারের অবস্থান থাকে,
    আগে এটা লগ ইন ছাড়াই যে কেউ দেখতে পেত।
    """

    def get(self, request):
        sql = 'SELECT * FROM v_farmer_directory WHERE 1 = 1'
        params = []

        district = request.query_params.get('district')
        upazila = request.query_params.get('upazila')
        flora = request.query_params.get('flora')

        if district:
            sql += ' AND district = %s'
            params.append(district)
        if upazila:
            sql += ' AND upazila = %s'
            params.append(upazila)
        if flora:
            # EXISTS — ভিউয়ের comma-জোড়া লেখায় LIKE করার চেয়ে নির্ভরযোগ্য।
            # খামারির ফুল = তাঁর খামারের বাক্সগুলোর মধু সংগ্রহে যে ফুল আছে
            # (আগে farm_flora junction-এ হাতে লেখা থাকত)
            sql += """ AND EXISTS (
                           SELECT 1
                             FROM harvests hv
                             JOIN flora fl ON fl.id = hv.flora_id
                             JOIN hives h  ON h.id = hv.hive_id
                             JOIN farms f  ON f.id = h.farm_id
                            WHERE f.owner_id = v_farmer_directory.user_id
                              AND fl.name = %s)"""
            params.append(flora)

        sql += ' ORDER BY name'
        return Response([self.shape(r) for r in dict_rows(sql, params)])

    @staticmethod
    def shape(r):
        """ভিউয়ের কলামের নাম → frontend যে নামগুলো চেনে।"""
        return {
            'id': r['user_id'],
            'name': r['name'],
            'phone': r['phone'],
            'farm': r['farm_name'],
            'district': r['district'] or '',
            'upazila': r['upazila'] or '',
            'lat': num(r['lat'], None),
            'lng': num(r['lng'], None),
            'type': r['farm_type'],
            'farms': num(r['farm_count']),
            'hives': num(r['hive_count']),
            'activeBoxes': num(r['active_hives']),
            'honeyProduced': num(r['total_honey_kg']),
            'flora': split_list(r['flora']),
            'exp': num(r['experience_years']),
            'rating': num(r['rating']),
            'regDate': bn_date(r['created_at']),
        }


class MapDataView(FarmerList):
    """GET /api/map-farmers/ — ম্যাপের জন্য একই তথ্য।

    আগে এই view-তে flora, rating আর honeyProduced কোডে বসানো ছিল
    (সবার জন্য একই) — এখন ভিউ থেকে আসল হিসাব আসে।
    """
