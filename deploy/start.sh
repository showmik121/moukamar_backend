#!/bin/sh
# container চালু হলে: ডাটাবেজ তৈরি -> migrate -> reference ডাটা -> gunicorn
# প্রতিটা ধাপ বারবার চালানো নিরাপদ, তাই প্রতি deploy-এ পুরোটাই চলে।
set -e

python deploy/bootstrap.py create-db
python manage.py migrate --noinput
python deploy/bootstrap.py seed-reference

exec gunicorn moukhamar.wsgi:application \
    --bind 0.0.0.0:8000 \
    --workers "${GUNICORN_WORKERS:-3}" \
    --timeout 60 \
    --access-logfile -
