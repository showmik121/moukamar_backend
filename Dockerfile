# মৌখামার — backend + web পাতা, একটা container-এ (Coolify বা যেকোনো Docker সার্ভারের জন্য)
#
# পাতা আর API একই ঠিকানা থেকে আসতে হয় (session cookie আর CSRF-এর জন্য),
# তাই frontend repo-র HTML/CSS/JS এখানেই আনা হয়, আর Django সেগুলো পাঠায়।
FROM python:3.12-slim

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    FRONTEND_DIR=/app/frontend

RUN apt-get update \
 && apt-get install -y --no-install-recommends git \
 && rm -rf /var/lib/apt/lists/*

WORKDIR /app

# mysqlclient বাদ: কোড pymysql ব্যবহার করে (moukhamar/__init__.py দেখুন),
# আর mysqlclient বানাতে বাড়তি C লাইব্রেরি লাগে।
# cryptography: MySQL 8-এর caching_sha2_password লগ ইনে pymysql-এর লাগে
# (MySQL restart-এর পর প্রথম সংযোগে), gunicorn: আসল web সার্ভার
COPY requirements.txt .
RUN grep -v '^mysqlclient' requirements.txt > /tmp/req.txt \
 && pip install --no-cache-dir -r /tmp/req.txt gunicorn==23.0.0 cryptography==43.0.3

COPY . .

# frontend-এ নতুন commit এলে এই ADD লাইন Docker cache ভেঙে দেয়,
# তাই প্রতিবার deploy-এ সবচেয়ে নতুন পাতাগুলোই আসে
ADD https://api.github.com/repos/showmik121/moukamar_frontend/commits/main /tmp/frontend-version.json
RUN git clone --depth 1 https://github.com/showmik121/moukamar_frontend.git "$FRONTEND_DIR" \
 && rm -rf "$FRONTEND_DIR/.git" "$FRONTEND_DIR/node_modules"

RUN useradd --create-home app && chown -R app /app
USER app

EXPOSE 8000
CMD ["sh", "deploy/start.sh"]
