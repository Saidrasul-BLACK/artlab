# ArtLab (Flutter)

Небольшое приложение для рисования: холст с фоном/кистью/ластиком, сохранение рисунков в облако (Firebase) и отображение в галерее, плюс экспорт (шаринг/сохранение в галерею).

## Технологии

- Flutter (Material 3 UI).
- State management: Riverpod (`ProviderScope`, `Provider`, `FutureProvider`, `StreamProvider`, `NotifierProvider`).
- Firebase:
  - `firebase_core` — инициализация Firebase.
  - `firebase_auth` — регистрация/логин/выход и `authStateChanges`.
  - `cloud_firestore` — хранение метаданных и PNG-байт (как `Blob`).
  - `firebase_storage` — подключено как зависимость (может использоваться для хранения файлов, если уйти от хранения байт в Firestore).
- Media / UI:
  - `image_picker` — выбор фонового изображения.
  - `share_plus` — шаринг PNG.
  - `image_gallery_saver_plus` — сохранение PNG в системную галерею.
  - `google_fonts` — Inter как основной шрифт темы.
- Utils:
  - `uuid` — генерация id изображений.
  - `image` — ресайз/сжатие PNG перед загрузкой.
  - `path_provider` — локальное сохранение PNG в documents directory.
- Dev tools:
  - `flutter_test`, `flutter_lints`, `flutter_launcher_icons`.
  - `flutter_local_notifications` — подключено как зависимость (если появятся уведомления).

## Архитектура

Проект разделён на уровни: `data` (модели/провайдеры/сервисы) и `presentation` (экраны/виджеты/тема).

- **Composition root (DI)**: `providers.dart`
  - Регистрируются сервисы (`AuthService`, `StorageService`, `DrawingService`) через `Provider`, чтобы их можно было переопределять в тестах/на окружениях.
  - `authStateProvider` (StreamProvider) — источник истины по текущей сессии.
- Use-cases через провайдеры:
  - `fetchImagesProvider` — загрузка галереи (FutureProvider).
  - `uploadImageProvider` / `deleteImageProvider` — команды (FutureProvider.family), после выполнения делают `ref.refresh(fetchImagesProvider)` чтобы инвалидировать кэш и перезагрузить список.
- UI слой (`presentation`):
  - `LoginScreen` / `RegisterScreen` — формы и валидация, вызывают `authService`.
  - `GalleryScreen` — показывает список изображений, открывает редактор на создание/редактирование.
  - `EditorScreen` — рисование + экспорт/сохранение.

## Рисование и экспорт

- Состояние рисования хранится в `DrawingState` и управляется `DrawingNotifier` (undo/redo, цвет, размер кисти, ластик, фоновая картинка).
- Холст рисуется через `CustomPainter` (отрисовка фона + штрихи).
- Экспорт выполняется через `RepaintBoundary -> toImage -> PNG bytes`; качество управляется `pixelRatio` (выше — чётче, но дороже по памяти/времени).
- Фоновая картинка декодируется из `Uint8List` в `ui.Image` через `decodeImageFromList`, чтобы painter оставался синхронным.

## Хранение данных

- Модель `ImageMetadata` содержит метаданные (id/title/createdAt/authorId) и опционально `pngBytes` для быстрого отображения через `Image.memory`.
- PNG хранится в Firestore как `Blob(Uint8List)`, но важно учитывать лимит размера документа Firestore (1 MiB), поэтому используется сжатие/ресайз перед загрузкой.

---

### Быстрый старт

1. `flutter pub get`
2. Настроить Firebase для платформ (генерируется `firebase_options.dart` через FlutterFire).
3. `flutter run`
