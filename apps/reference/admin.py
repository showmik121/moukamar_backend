from django.contrib import admin

from .models import Disease, DiseaseStep, Flora

# months, crops, bee_species আর symptoms টেবিল আর নেই — মাস, ফসল আর
# প্রজাতির তালিকা apps/reference/constants.py-এ, লক্ষণ রোগের ধাপে (kind='symptom')


@admin.register(Flora)
class FloraAdmin(admin.ModelAdmin):
    list_display = ['name', 'where_found', 'bloom_from', 'bloom_to', 'is_dearth']


class DiseaseStepInline(admin.TabularInline):
    model = DiseaseStep
    extra = 1


@admin.register(Disease)
class DiseaseAdmin(admin.ModelAdmin):
    inlines = [DiseaseStepInline]
    list_display = ['name', 'kind', 'risk']
    list_filter = ['risk', 'kind']
