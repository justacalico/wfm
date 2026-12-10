// coverage:ignore-file

// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Russian (`ru`).
class AppLocalizationsRu extends AppLocalizations {
  AppLocalizationsRu([String locale = 'ru']) : super(locale);

  @override
  String get appTitle => 'WFM';

  @override
  String get tagline => 'Все фильмы класса в одном месте.';

  @override
  String get heroBody =>
      'WFM: самостоятельно размещаемый менеджер медиа для школьных кинопрограмм. Ученики загружают отснятое, пишут сценарии, рисуют раскадровки, монтируют в браузерном редакторе и ставят рендеры в очередь. Учителя управляют аккаунтами, заданиями и активностью.';

  @override
  String get featureEditTitle => 'Сценарий, раскадровка, монтаж';

  @override
  String get featureEditBody =>
      'Сценарии в ScriptCraft, раскадровки в DeckCraft и таймлайн в FilmCraft: всё в браузере.';

  @override
  String get featureMediaTitle => 'Порядок в медиа';

  @override
  String get featureMediaBody =>
      'Папки для футажа, аудио, изображений, сценариев, раскадровок и экспортов.';

  @override
  String get featureRenderTitle => 'Рендер на сервере';

  @override
  String get featureRenderBody =>
      'Очередь экспортов на сервере или удалённых узлах.';

  @override
  String get featureSchoolTitle => 'Для школ';

  @override
  String get featureSchoolBody =>
      'Роли ученик, модератор, учитель и админ, задания и журнал аудита.';

  @override
  String get downloadsTitle => 'Загрузки';

  @override
  String get downloadsBody =>
      'Скачайте последний релиз прямо с GitLab. Сборки для desktop, web и mobile собраны здесь и не загромождают главную страницу.';

  @override
  String get releasesError => 'Не удалось загрузить список релизов.';

  @override
  String get viewAllReleases => 'Все релизы на GitLab';

  @override
  String get licenseNote => 'Свободное ПО с открытым кодом (AGPL-3.0).';

  @override
  String get themeSystem => 'Системная';

  @override
  String get themeLight => 'Светлая';

  @override
  String get themeDark => 'Тёмная';

  @override
  String get themeOled => 'OLED';

  @override
  String get language => 'Язык';

  @override
  String get langSystem => 'Системный';

  @override
  String get showcaseScript => 'Напишите сценарий до съёмок';

  @override
  String get showcaseTimeline => 'Монтаж на таймлайне в браузере';

  @override
  String get showcaseFiles => 'У каждого проекта свои папки';

  @override
  String get showcaseRenders => 'Экспорты завершаются на сервере';

  @override
  String get screenshotsTitle => 'Скриншоты';

  @override
  String get navHome => 'Главная';

  @override
  String get navInfo => 'Обзор';

  @override
  String get navServer => 'Сервер';

  @override
  String get navClients => 'Клиенты';

  @override
  String get navDeployment => 'Развёртывание';

  @override
  String get navDownloads => 'Загрузки';

  @override
  String get heroEyebrow =>
      'Самостоятельное размещение видеопроизводства для школ';

  @override
  String get heroPrimaryAction => 'Создать сервер';

  @override
  String get heroSecondaryAction => 'Загрузки';

  @override
  String get heroCardTitle => 'Сделано для класса';

  @override
  String get heroCardBody =>
      'Один сервер хранит вместе футаж, сценарии, раскадровки, монтаж, рендеры и аккаунты.';

  @override
  String get workflowTitle => 'От первой идеи до финального рендера';

  @override
  String get workflowBody =>
      'Ученики проходят написание, планирование, съёмку, монтаж и проверку без копирования файлов между сервисами.';

  @override
  String get screenshotsBody =>
      'Нажмите на скриншот, чтобы рассмотреть его ближе.';

  @override
  String get viewScreenshot => 'Открыть скриншот';

  @override
  String get closeImageViewer => 'Закрыть просмотр изображения';

  @override
  String get footerSource => 'Исходный код на GitLab';

  @override
  String get infoTitle => 'Система производства, а не просто хранилище';

  @override
  String get infoIntro =>
      'WFM даёт классу одно место для всего цикла: от сценария и раскадровки до монтажа, проверки и финального экспорта.';

  @override
  String get infoEditorsTitle => 'Встроенные редакторы';

  @override
  String get infoEditorsBody =>
      'ScriptCraft отвечает за сценарии, DeckCraft за раскадровки, а FilmCraft за таймлайн. Всё работает прямо в браузере.';

  @override
  String get infoWorkflowTitle => 'Рабочий процесс класса';

  @override
  String get infoWorkflowBody =>
      'В проектах есть управляемые папки и общая структура, поэтому ученики всегда знают, где лежат футаж, сценарии, раскадровки и экспорты.';

  @override
  String get infoRolesTitle => 'Роли как в школе';

  @override
  String get infoRolesBody =>
      'Права ученика, модератора, учителя, админа и владельца разделены. Руководители видят только созданную ими ветку аккаунтов.';

  @override
  String get infoControlTitle => 'Контроль учителя';

  @override
  String get infoControlBody =>
      'Задания, аккаунты, объявления, квоты и активность управляются школой, а не внешним сервисом.';

  @override
  String get serverTitle => 'Создать сервер';

  @override
  String get serverIntro =>
      'Для первой установки хватит небольшого контейнера Docker. База данных и медиа остаются в одном постоянном томе.';

  @override
  String get serverStepDockerTitle => 'Запустите контейнер';

  @override
  String get serverStepDockerBody =>
      'Используйте опубликованный образ и храните базу данных с медиа в одном томе.';

  @override
  String get serverDockerCommand =>
      'docker run -d --name wfm -p 8080:8080 -v wfm-data:/data registry.gitlab.com/httpanimations/wfm:latest';

  @override
  String get serverStepOwnerTitle => 'Создайте аккаунт владельца';

  @override
  String get serverStepOwnerBody =>
      'Откройте сервер в браузере и завершите первичную настройку. Первый аккаунт становится владельцем.';

  @override
  String get serverStepStorageTitle => 'Выберите хранилище';

  @override
  String get serverStepStorageBody =>
      'Для небольшой установки подойдут SQLite и локальное хранилище. Когда школе нужно больше, доступны Postgres и S3-совместимое хранилище.';

  @override
  String get serverStepRenderTitle => 'Включите рендер';

  @override
  String get serverStepRenderBody =>
      'Включите встроенный узел рендера или подключите свободные компьютеры как удалённые узлы.';

  @override
  String get serverComposeTitle => 'Нужен Compose?';

  @override
  String get serverComposeBody =>
      'Используйте deploy/docker-compose.yaml, затем обновляйте командой:';

  @override
  String get serverComposeCommand =>
      'docker compose pull && docker compose up -d';

  @override
  String get serverTruenasTitle => 'TrueNAS SCALE';

  @override
  String get serverTruenasBody =>
      'Установите как пользовательское приложение, пробросьте порт контейнера 8080 и смонтируйте dataset в /data.';

  @override
  String get serverNextTitle => 'После настройки';

  @override
  String get serverNextBody =>
      'Создайте аккаунты учителей и учеников, затем подключите клиенты на каждом устройстве.';

  @override
  String get clientsTitle => 'Подключить клиенты';

  @override
  String get clientsIntro =>
      'Веб-приложение уже встроено. Клиенты desktop и mobile используют те же аккаунты и адрес сервера.';

  @override
  String get clientsWebTitle => 'Браузер';

  @override
  String get clientsWebBody =>
      'Откройте адрес сервера и войдите. Редакторы работают в браузере, поэтому ничего устанавливать не нужно.';

  @override
  String get clientsDesktopTitle => 'Desktop';

  @override
  String get clientsDesktopBody =>
      'Установите пакет для Windows, macOS или Linux, чтобы получить нативный клиент с интеграцией редакторов для desktop.';

  @override
  String get clientsMobileTitle => 'Mobile';

  @override
  String get clientsMobileBody =>
      'Пакеты Android прилагаются к каждому релизу. iOS доступна как неподписанная сборка через источник AltStore.';

  @override
  String get clientsAccountsTitle => 'Создание аккаунтов';

  @override
  String get clientsAccountsBody =>
      'Владельцы создают админов и учителей. Учителя могут создавать учеников в своей части школьного дерева.';

  @override
  String get clientsDownloadsAction => 'Скачать клиенты';

  @override
  String get deploymentTitle => 'Развёртывание для школы';

  @override
  String get deploymentIntro =>
      'Запустите WFM на небольшом сервере, NAS или виртуальной машине, затем добавьте HTTPS и резервные копии.';

  @override
  String get deploymentProxyTitle => 'Поставьте за HTTPS';

  @override
  String get deploymentProxyBody =>
      'Используйте школьный reverse proxy или сервис вроде Caddy или nginx. Включите secure cookies и настройте доверенные прокси.';

  @override
  String get deploymentDatabaseTitle => 'Выберите базу данных';

  @override
  String get deploymentDatabaseBody =>
      'Для простой установки оставьте SQLite. Используйте Postgres, если системой управляет несколько сотрудников или школа уже эксплуатирует его.';

  @override
  String get deploymentStorageTitle => 'Спланируйте хранение медиа';

  @override
  String get deploymentStorageBody =>
      'Локальные папки проще. S3-совместимое хранилище может распределять или реплицировать медиа между узлами.';

  @override
  String get deploymentBackupTitle => 'Копируйте нужные данные';

  @override
  String get deploymentBackupBody =>
      'Сохраняйте базу данных, медиа-том или bucket, а также окружение развёртывания. Вместе их достаточно, чтобы восстановить сервис.';

  @override
  String get deploymentUpdateTitle => 'Обновляйте безопасно';

  @override
  String get deploymentUpdateBody =>
      'Скачайте новый образ, пересоздайте контейнер и проверьте журналы сервера, прежде чем сообщать ученикам о возвращении сервиса.';

  @override
  String get deploymentUpdateCommand =>
      'docker compose pull && docker compose up -d';

  @override
  String get deploymentYoutubeTitle => 'Необязательная загрузка на YouTube';

  @override
  String get deploymentYoutubeBody =>
      'Добавьте Google OAuth client, если готовые рендеры должны загружаться прямо на каналы учеников или школы.';

  @override
  String get deploymentChecklistTitle => 'Контрольный список запуска';

  @override
  String get deploymentChecklistOne => 'HTTPS включён, secure cookies активны';

  @override
  String get deploymentChecklistTwo =>
      'Первый аккаунт владельца использует надёжный пароль';

  @override
  String get deploymentChecklistThree =>
      'Существует резервная копия базы данных, медиа и конфигурации';
}
