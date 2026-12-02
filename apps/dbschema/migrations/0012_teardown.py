"""৩০ টেবিল থেকে ১৫ টেবিলে নামার আগে পুরনো SQL জিনিসগুলো সরানো।

কেন দরকার:
  পরের app migration গুলো (accounts, farms, alerts, reference, community,
  trust-এর 0002) টেবিল মুছবে, কলাম বদলাবে। পুরনো trigger, view, CHECK
  তখনো বসে থাকলে সেগুলো হয় ভাঙবে, নয় migration আটকে দেবে:
    • MySQL এমন কলাম মুছতে দেয় না যেটা কোনো CHECK ব্যবহার করে
    • পুরনো trigger মোছা টেবিলে (audit_log) লিখতে গিয়ে ভেঙে পড়বে —
      ডাটা সরানোর UPDATE চললেই trigger চলে
    • ভিউ আর routine মোছা টেবিল ও কলাম পড়ে
  তাই sql/legacy/-এর হিমায়িত কপির *_down.sql গুলো চালিয়ে সব সরানো হয়।
  নতুন ১৫ টেবিলের জন্য নতুন করে বসায় 0013_rebuild।

ক্রম: আগে trigger আর event (এগুলো অন্য সব কিছু ডাকে), তারপর procedure,
function, view, index, আর শেষে CHECK।

04_fk_actions_down এখানে চালানো হয় না: FOREIGN KEY-র নাম Django নিজে
information_schema থেকে খুঁজে নেয়, তাই আমাদের দেওয়া fk_* নাম থাকলেও
টেবিল বদলাতে অসুবিধা নেই। ON DELETE নিয়ম 0013 আবার বসায়।

উল্টো দিকে (migrate dbschema 0011) একই legacy ফাইলগুলোর up অংশ চলে।
"""

from django.db import migrations

from apps.dbschema.sqlfiles import sql_file_operation


def legacy(name):
    """sql/legacy/<name>.sql ও তার _down — উল্টো জোড়ায় (এখানে down-ই আগে)।"""
    return sql_file_operation(f'legacy/{name}_down.sql', f'legacy/{name}.sql')


class Migration(migrations.Migration):

    dependencies = [
        ('dbschema', '0011_overdue_never_inspected'),
    ]

    operations = [
        legacy('08_triggers'),
        legacy('09_events'),
        legacy('07_procedures'),
        legacy('06_functions'),
        legacy('05_views'),
        legacy('03_indexes'),
        legacy('02_constraints'),
    ]
