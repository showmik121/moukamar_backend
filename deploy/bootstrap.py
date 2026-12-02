"""Container চালুর সময়ের দুটো কাজ (deploy/start.sh থেকে চলে)।

    python deploy/bootstrap.py create-db
        ডাটাবেজ না থাকলে utf8mb4_unicode_ci দিয়ে বানায় (sql/01-এর মতো)।
        MySQL তখনো চালু না হলে ২ সেকেন্ড পরপর ৬০ বার চেষ্টা করে।

    python deploy/bootstrap.py seed-reference
        diseases টেবিল খালি থাকলে sql/10_seed.sql চালায় (জেলা, উপজেলা, রোগ, ফুল)।
        আগেই ভরা থাকলে কিছু করে না, তাই প্রতিবার চালানো নিরাপদ।
        (আগে months টেবিল দেখা হতো; ১৫ টেবিলের নকশায় সেটা আর নেই।)

লোকাল কম্পিউটারে এর দরকার নেই, সেখানে README-র ধাপগুলোই চলে।
"""

import os
import sys
import time
from pathlib import Path

BASE_DIR = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(BASE_DIR))
DB_NAME = os.environ.get('DB_NAME', 'moukhamar_db')


def create_db():
    import pymysql

    for _ in range(60):
        try:
            conn = pymysql.connect(
                host=os.environ.get('DB_HOST', '127.0.0.1'),
                port=int(os.environ.get('DB_PORT', '3306')),
                user=os.environ.get('DB_USER', 'root'),
                password=os.environ.get('DB_PASSWORD', ''),
                charset='utf8mb4',
                autocommit=True,
            )
            break
        except pymysql.err.OperationalError as exc:
            print(f'MySQL এখনো তৈরি নয় ({exc.args[0]}), ২ সেকেন্ড পরে আবার চেষ্টা...', flush=True)
            time.sleep(2)
    else:
        sys.exit('MySQL-এ সংযোগ হলো না। DB_HOST, DB_USER আর DB_PASSWORD দেখুন।')

    with conn.cursor() as cur:
        cur.execute(
            f'CREATE DATABASE IF NOT EXISTS `{DB_NAME}` '
            'CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci'
        )
    conn.close()
    print(f'ডাটাবেজ তৈরি আছে: {DB_NAME}', flush=True)


def seed_reference():
    os.environ.setdefault('DJANGO_SETTINGS_MODULE', 'moukhamar.settings')
    import django

    django.setup()
    from django.db import connection

    from apps.dbschema.sqlfiles import split_statements

    with connection.cursor() as cur:
        cur.execute('SELECT COUNT(*) FROM diseases')
        if cur.fetchone()[0]:
            print('reference ডাটা আগেই আছে, seed বাদ।', flush=True)
            return

        sql = (BASE_DIR / 'sql' / '10_seed.sql').read_text(encoding='utf-8')
        for statement in split_statements(sql):
            cur.execute(statement)
            if cur.description:  # ফাইলের শেষের যাচাইয়ের SELECT
                cur.fetchall()
    print('reference ডাটা ভরা হলো (sql/10_seed.sql)।', flush=True)


if __name__ == '__main__':
    actions = {'create-db': create_db, 'seed-reference': seed_reference}
    if len(sys.argv) != 2 or sys.argv[1] not in actions:
        sys.exit('ব্যবহার: python deploy/bootstrap.py create-db | seed-reference')
    actions[sys.argv[1]]()
