from rest_framework.permissions import SAFE_METHODS, BasePermission


def is_app_admin(user):
    """অ্যাডমিন — role='admin' অথবা Django-র staff/superuser।"""
    return bool(user and user.is_authenticated
                and (user.role == 'admin' or user.is_staff or user.is_superuser))


class IsAppAdmin(BasePermission):
    """শুধু অ্যাডমিন ঢুকতে পারবেন।

    আগে /api/auth/users/ সবার জন্য খোলা ছিল — লগ ইন ছাড়াই যে কেউ সব
    ব্যবহারকারীর ফোন নম্বর ও ইমেইল দেখতে পেত।
    """

    message = 'এই পাতা শুধু অ্যাডমিনের জন্য'

    def has_permission(self, request, view):
        return is_app_admin(request.user)


class FarmerWritesOnly(BasePermission):
    """খামার, বাক্স, রানী, পরিদর্শন আর মধুর হিসাব শুধু খামারি লেখেন।

    কৃষকের কাজ শুধু স্প্রে-র খবর দেওয়া, আর অ্যাডমিন সবার তথ্য দেখেন —
    তাঁদের নিজের খামার নেই। আগে frontend-এ মেনু লুকানো থাকলেও API
    সরাসরি ডাকলে কৃষক বা অ্যাডমিন খামার-বাক্স বানাতে পারতেন।

    পড়া (GET) লগ ইন করা সবার জন্য খোলা — এই view গুলো শুধু নিজের
    খামারের সারি দেখায়, তাই অন্যদের তালিকা এমনিতেই খালি আসে।
    """

    message = 'খামার, বাক্স আর মধুর হিসাব শুধু খামারি যোগ বা বদলাতে পারেন'

    def has_permission(self, request, view):
        user = request.user
        if not (user and user.is_authenticated):
            return False
        if request.method in SAFE_METHODS:
            return True
        return user.role == 'farmer'
