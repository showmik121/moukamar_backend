"""কমিউনিটি (ফোরাম) ফিচার পুরোপুরি সরানো।

posts, comments, tags, post_tags আর post_votes — পাঁচটা টেবিলই মোছা হয়।
আগে মন্তব্য আর upvote (এরা posts-এর উপর FK রাখে), তারপর পোস্ট (সাথে
post_tags junction), শেষে ট্যাগ।

dbschema-র 0012_teardown আগে চলে — upvote গোনার trigger আর posts-এর
CHECK সে আগেই সরিয়ে দেয়।
"""

from django.db import migrations


class Migration(migrations.Migration):

    dependencies = [
        ('community', '0001_initial'),
        ('dbschema', '0012_teardown'),
    ]

    operations = [
        migrations.DeleteModel(
            name='Comment',
        ),
        migrations.DeleteModel(
            name='PostVote',
        ),
        migrations.DeleteModel(
            name='Post',
        ),
        migrations.DeleteModel(
            name='Tag',
        ),
    ]
