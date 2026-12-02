from django.contrib import admin
from django.contrib.auth.admin import UserAdmin as BaseUserAdmin

from .models import User


@admin.register(User)
class UserAdmin(BaseUserAdmin):
    list_display = ['name', 'phone', 'email', 'role', 'upazila']
    list_filter = ['role', 'is_active']
    search_fields = ['phone', 'email', 'name']
    ordering = ['-created_at']
    # খামারি ও কৃষকের ঘর আগে আলাদা inline-এ (profile টেবিল) ছিল — এখন users-এরই কলাম
    fieldsets = (
        (None, {'fields': ('phone', 'email', 'password')}),
        ('ব্যক্তিগত তথ্য', {'fields': ('name', 'role', 'upazila')}),
        ('খামারির তথ্য', {'fields': ('farm_name', 'farm_type', 'experience_years', 'rating')}),
        ('কৃষকের তথ্য', {'fields': ('main_crop',)}),
        ('অনুমতি', {'fields': ('is_active', 'is_staff', 'is_superuser')}),
    )
    add_fieldsets = (
        (None, {'classes': ('wide',), 'fields': ('phone', 'email', 'name', 'role', 'password1', 'password2')}),
    )
