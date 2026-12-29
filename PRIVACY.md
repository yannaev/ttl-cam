# Privacy Policy — TTL Cam

**Effective date:** December 29, 2026

**TTL Cam** is designed from the ground up to protect your privacy and keep your personal Photos library clean.

## Data Collection

**TTL Cam does not collect, store, transmit, or share any personal data.**

- No user accounts or registration.
- No analytics, crash trackers, advertising SDKs, or third-party telemetry.
- No cloud synchronization or remote servers.

## Local Photo Storage

- Photos captured in TTL Cam are stored strictly inside the app's private local sandbox on your iPhone.
- All stored photos, thumbnails, and metadata are explicitly excluded from iCloud and device backups (`isExcludedFromBackup = true`).
- Each photo is automatically and permanently deleted from the app once its user-configured lifetime (TTL) expires, or immediately when you delete it manually.

## Permissions

- **Camera**: Used solely to display the live viewfinder and capture temporary photos on your device.
- **Clipboard**: When enabled, captured photos are copied to the iOS system clipboard (`UIPasteboard`) so you can paste them into other apps or across your own Apple devices via Universal Clipboard.
- **Photos Library (Add Only)**: TTL Cam never requests permission to read your Photos library. Write-only permission (`Add Photos Only`) is requested only if and when you explicitly tap **Save to Photos** on a photo.

## Contact

If you have any questions about this Privacy Policy, please open an issue at:
https://github.com/yannaev/ttl-cam/issues

---

# Политика конфиденциальности — TTL Cam

**Дата вступления в силу:** 29 декабря 2026 г.

**TTL Cam** создан для быстрой съёмки временных технических фотографий без захламления системной галереи и с полным сохранением приватности.

## Сбор данных

**TTL Cam не собирает, не передаёт и не обрабатывает никакие персональные данные.**

- Нет аккаунтов и регистрации.
- Нет аналитики, рекламы, трекеров и сторонних SDK.
- Нет облачной синхронизации и удалённых серверов.

## Локальное хранение фотографий

- Все снимки хранятся исключительно в локальной песочнице приложения на вашем iPhone.
- Все файлы снимков, миниатюры и метаданные исключены из резервных копий iCloud (`isExcludedFromBackup = true`).
- Фотографии автоматически и безвозвратно удаляются по истечении заданного вами времени жизни (TTL), либо мгновенно при удалении вручную.

## Разрешения

- **Камера**: используется только для видоискателя и съёмки временных фотографий.
- **Буфер обмена**: при включённой настройке снимок копируется в системный буфер обмена iOS (`UIPasteboard`) для мгновенной вставки в другие приложения или на ваш Mac через Universal Clipboard.
- **Фото (только добавление)**: приложение никогда не запрашивает доступ на чтение вашей медиатеки «Фото». Доступ на запись запрашивается только при явном нажатии кнопки **«Сохранить в Фото»**.

## Контакты

По вопросам конфиденциальности: https://github.com/yannaev/ttl-cam/issues
