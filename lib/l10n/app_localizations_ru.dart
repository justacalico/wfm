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
  String get cancel => 'Отмена';

  @override
  String get ok => 'OK';

  @override
  String get confirm => 'Подтвердить';

  @override
  String get done => 'Готово';

  @override
  String get save => 'Сохранить';

  @override
  String get delete => 'Удалить';

  @override
  String get rename => 'Переименовать';

  @override
  String get fileExists => 'Файл с таким именем уже существует.';

  @override
  String get extensionLocked =>
      'Изменение расширения повредит файл, поэтому действие заблокировано.';

  @override
  String get renameFailed => 'Не удалось переименовать файл.';

  @override
  String get download => 'Скачать';

  @override
  String get close => 'Закрыть';

  @override
  String get windowMinimize => 'Свернуть';

  @override
  String get windowZoom => 'Масштабировать';

  @override
  String get openExternally => 'Открыть во внешнем проигрывателе';

  @override
  String get playbackError => 'Не удалось воспроизвести файл.';

  @override
  String get play => 'Воспроизвести';

  @override
  String get pause => 'Пауза';

  @override
  String get mute => 'Отключить звук';

  @override
  String get unmute => 'Включить звук';

  @override
  String get create => 'Создать';

  @override
  String get refresh => 'Обновить';

  @override
  String get uploadingFiles => 'Загрузка файлов';

  @override
  String uploadProgress(Object done, Object total) {
    return 'Загружено $done из $total';
  }

  @override
  String get uploadQueued => 'В очереди';

  @override
  String get uploadFinished => 'Загрузка завершена';

  @override
  String get uploadFinishedWithErrors => 'Загрузка завершена с ошибками';

  @override
  String uploadsFailed(Object count) {
    return 'Ошибок: $count';
  }

  @override
  String get uploadsContinue =>
      'Загрузка продолжится, если закрыть эту панель.';

  @override
  String get upload => 'Загрузить';

  @override
  String get enable => 'Включить';

  @override
  String get disable => 'Отключить';

  @override
  String get logout => 'Выйти';

  @override
  String get welcomeTitle => 'Добро пожаловать в WFM';

  @override
  String get setupSubtitle =>
      'Создайте учётную запись владельца, чтобы начать.';

  @override
  String get yourName => 'Ваше имя';

  @override
  String get username => 'Имя пользователя';

  @override
  String get password => 'Пароль';

  @override
  String get creating => 'Создание…';

  @override
  String get createOwner => 'Создать владельца';

  @override
  String get signIn => 'Войти';

  @override
  String get signingIn => 'Вход…';

  @override
  String signInFailed(Object error) {
    return 'Ошибка входа: $error';
  }

  @override
  String get trustedProxies => 'Доверенные прокси';

  @override
  String get trustedProxiesHint =>
      'IP-адреса или CIDR через запятую, например 10.0.0.1, 172.16.0.0/12';

  @override
  String get navHome => 'Главная';

  @override
  String get navProjects => 'Проекты';

  @override
  String get navManage => 'Управление';

  @override
  String get navSettings => 'Настройки';

  @override
  String greeting(Object name) {
    return 'Привет, $name';
  }

  @override
  String get projects => 'Проекты';

  @override
  String get newProject => 'Новый проект';

  @override
  String get projectName => 'Название проекта';

  @override
  String get noProjects => 'Проектов пока нет. Создайте первый.';

  @override
  String editedAgo(Object when) {
    return 'Изменён $when';
  }

  @override
  String get editInFilmcraft => 'Редактировать';

  @override
  String get openScript => 'Писать сценарий';

  @override
  String get openBoards => 'Планировать раскадровку';

  @override
  String get renameProject => 'Переименовать проект';

  @override
  String get displayName => 'Отображаемое имя';

  @override
  String get deleteProject => 'Удалить проект';

  @override
  String deleteAccountBody(Object name) {
    return 'Удалить «$name»? Это действие нельзя отменить. Введите свой пароль для подтверждения.';
  }

  @override
  String deleteProjectBody(Object name) {
    return 'Удалить «$name» со всеми медиафайлами? Это действие нельзя отменить.';
  }

  @override
  String get back => 'Назад';

  @override
  String get addToFolder => 'Добавить в папку';

  @override
  String get moveToFolder => 'Переместить в папку';

  @override
  String get noFolder => 'Без папки';

  @override
  String get renameFolder => 'Переименовать папку';

  @override
  String deleteFolderBody(Object name) {
    return 'Удалить папку «$name»? Проекты и вложенные папки сохранятся и будут перемещены наружу.';
  }

  @override
  String get noMatchingProjects => 'Нет проектов, подходящих под поиск.';

  @override
  String get noMatchingShortcuts => 'Нет подходящих сочетаний клавиш.';

  @override
  String get files => 'Файлы';

  @override
  String get renders => 'Рендеры';

  @override
  String get emptyFolder => 'Пустая папка';

  @override
  String get emptyFolderUpload =>
      'Пустая папка. Нажмите «Загрузить», чтобы добавить файлы.';

  @override
  String get newFolder => 'Новая папка';

  @override
  String get folderName => 'Имя папки';

  @override
  String get newName => 'Новое имя';

  @override
  String deleteFileBody(Object path) {
    return 'Удалить «$path»?';
  }

  @override
  String get noRenders => 'Рендеров пока нет.';

  @override
  String get renderOutputMissing => 'Файл результата отсутствует';

  @override
  String get renderQueue => 'Очередь';

  @override
  String get renderQueueEmpty => 'Пока нет задач рендеринга.';

  @override
  String get renderQueueLoadError => 'Не удалось загрузить задачи рендеринга.';

  @override
  String get clearQueue => 'Очистить очередь';

  @override
  String clearQueueBody(Object count) {
    return 'Удалить $count неактивных задач рендеринга из очереди? Экспортированные файлы сохранятся.';
  }

  @override
  String get openProject => 'Открыть проект';

  @override
  String get renderStatusQueued => 'В очереди';

  @override
  String get renderStatusRunning => 'Рендеринг';

  @override
  String get renderStatusDone => 'Готово';

  @override
  String get renderStatusFailed => 'Ошибка';

  @override
  String get renderStatusCanceled => 'Отменён';

  @override
  String get newRender => 'Новый рендер';

  @override
  String get render => 'Рендер';

  @override
  String get queuing => 'В очередь…';

  @override
  String renderStatus(Object status, Object when) {
    return '$status  ·  $when';
  }

  @override
  String get renderAlreadyActive => 'Для этого проекта уже идёт рендер.';

  @override
  String get outputName => 'Имя файла';

  @override
  String get resolution => 'Разрешение';

  @override
  String get addClips => 'Добавьте клипы из списка файлов';

  @override
  String clipsCount(Object count) {
    return 'Клипы ($count)';
  }

  @override
  String browseFolder(Object folder) {
    return 'Папка: $folder';
  }

  @override
  String get manage => 'Управление';

  @override
  String get nothingToManage => 'Нечего управлять.';

  @override
  String get accounts => 'Учётные записи';

  @override
  String get classes => 'Классы';

  @override
  String get schoolClass => 'Класс';

  @override
  String get newClass => 'Новый класс';

  @override
  String get className => 'Название класса';

  @override
  String get renameClass => 'Переименовать класс';

  @override
  String get noClasses => 'Классов пока нет';

  @override
  String get unmanagedClass => 'Без класса';

  @override
  String memberCount(Object count) {
    return '$count участников';
  }

  @override
  String get moveToClass => 'Переместить в класс';

  @override
  String deleteClassBody(Object name) {
    return 'Удалить класс \"$name\"? Участники перейдут в \"Без класса\".';
  }

  @override
  String get add => 'Добавить';

  @override
  String get remove => 'Убрать';

  @override
  String get coTeachers => 'Сопреподаватели';

  @override
  String coTeacherCount(Object count) {
    return 'сопреподавателей: $count';
  }

  @override
  String get addCoTeacher => 'Добавить сопреподавателя';

  @override
  String get coTeacherNew => 'Создать новую учётную запись';

  @override
  String removeCoTeacherBody(Object name) {
    return 'Убрать $name из сопреподавателей? Учётная запись останется.';
  }

  @override
  String get activity => 'Активность';

  @override
  String get renderNodes => 'Узлы рендера';

  @override
  String get newAccount => 'Новая учётная запись';

  @override
  String get editAccount => 'Изменить учётную запись';

  @override
  String get name => 'Имя';

  @override
  String get role => 'Роль';

  @override
  String get studentIdOptional => 'ID (необязательно)';

  @override
  String get noteOptional => 'Заметка (до 20 символов)';

  @override
  String get resetPassword => 'Сбросить пароль';

  @override
  String resetPasswordTitle(Object username) {
    return 'Сброс пароля: $username';
  }

  @override
  String get newPassword => 'Новый пароль';

  @override
  String get passwordReset => 'Пароль сброшен';

  @override
  String get disabledSuffix => '  (отключён)';

  @override
  String userLine(Object username, Object when) {
    return '@$username  ·  последний вход $when';
  }

  @override
  String get gridView => 'Сетка';

  @override
  String get searchProjects => 'Поиск проектов';

  @override
  String get sortProjects => 'Сортировка проектов';

  @override
  String get sortCreated => 'Дата создания';

  @override
  String get sortActivity => 'Последняя активность';

  @override
  String get pinProject => 'Закрепить проект';

  @override
  String get unpinProject => 'Открепить проект';

  @override
  String get preload => 'Предзагрузка';

  @override
  String get listView => 'Список';

  @override
  String get noAccounts => 'Аккаунтов пока нет.';

  @override
  String get nothingRecorded => 'Записей пока нет.';

  @override
  String get newNode => 'Новый ключ API рендера';

  @override
  String get nodeName => 'Имя ключа';

  @override
  String nodeCreatedTitle(Object name) {
    return 'Ключ API рендера «$name» создан';
  }

  @override
  String get nodeTokenNote =>
      'Сохраните этот ключ API, он показывается один раз. Запустите узел командой:';

  @override
  String get internalNodeName => 'Этот сервер';

  @override
  String get internalNodeSubtitle => 'Работает на этом сервере';

  @override
  String get noNodes => 'Узлов рендера нет.';

  @override
  String lastSeen(Object when) {
    return 'был в сети $when';
  }

  @override
  String get deleteNode => 'Удалить узел';

  @override
  String deleteNodeBody(Object name) {
    return 'Удалить узел «$name»?';
  }

  @override
  String get settings => 'Настройки';

  @override
  String get language => 'Язык';

  @override
  String get langSystem => 'Системный';

  @override
  String get theme => 'Тема';

  @override
  String get themeSystem => 'Системная';

  @override
  String get themeLight => 'Светлая';

  @override
  String get themeDark => 'Тёмная';

  @override
  String get themeOled => 'OLED';

  @override
  String get changePassword => 'Сменить пароль';

  @override
  String get currentPassword => 'Текущий пароль';

  @override
  String get passwordChanged => 'Пароль изменён';

  @override
  String get serverSection => 'Сервер';

  @override
  String get videosEnabled => 'Вкладка «Видео»';

  @override
  String get videosEnabledHint =>
      'Позволяет всем просматривать общие видео и выбирать, показывать ли их в WFM.';

  @override
  String get pagesSection => 'Страницы';

  @override
  String get pagesSectionHint =>
      'Выберите, какие страницы доступны. Проекты, уведомления, очередь и настройки остаются.';

  @override
  String get homeEnabled => 'Вкладка «Главная»';

  @override
  String get homeEnabledHint => 'Показывать главную страницу.';

  @override
  String get sharedEnabled => 'Вкладка «Доступ»';

  @override
  String get sharedEnabledHint => 'Показывать проекты, которыми поделились.';

  @override
  String get announcementsEnabled => 'Вкладка «Объявления»';

  @override
  String get announcementsEnabledHint => 'Показывать объявления.';

  @override
  String get manageEnabled => 'Вкладка «Управление»';

  @override
  String get manageEnabledHint =>
      'Показывать управление аккаунтами и сервером.';

  @override
  String get logsPageEnabled => 'Вкладка «Журнал сервера»';

  @override
  String get logsPageEnabledHint => 'Показывать страницу журнала сервера.';

  @override
  String get downloadsEnabled => 'Вкладка «Загрузки»';

  @override
  String get downloadsEnabledHint =>
      'Показывать загрузки для компьютера и телефона.';

  @override
  String get trustedProxiesHelp =>
      'X-Forwarded-For принимается только с этих адресов. Оставьте пустым, если сервер не за обратным прокси.';

  @override
  String get enforceHttps => 'Требовать HTTPS';

  @override
  String get enforceHttpsHint =>
      'Перенаправлять весь HTTP-трафик на HTTPS. За обратным прокси сначала добавьте его в доверенные прокси.';

  @override
  String get enforceHttpsLocked =>
      'Заблокировано конфигурацией сервера (WFM_ENFORCE_HTTPS).';

  @override
  String get allowOutdatedWebClients => 'Разрешить устаревшие веб-клиенты';

  @override
  String get allowOutdatedDesktopClients =>
      'Разрешить устаревшие настольные клиенты';

  @override
  String get allowOutdatedMobileClients =>
      'Разрешить устаревшие мобильные клиенты';

  @override
  String get allowOutdatedClientsHint =>
      'Разрешить подключение приложений со старой версией. Выключите, когда все обновятся.';

  @override
  String get backupLimit =>
      'Максимум резервных копий на проект (по умолчанию 5)';

  @override
  String get createBackup => 'Создать резервную копию';

  @override
  String get backupCreated => 'Резервная копия создана';

  @override
  String get backupNothingToSave => 'Пока нечего резервировать.';

  @override
  String backupLimitReached(Object limit) {
    return 'Достигнут лимит резервных копий ($limit). Перезаписать самую старую копию?';
  }

  @override
  String get settingsSaved => 'Настройки сохранены';

  @override
  String get checkUpdates => 'Проверить обновления';

  @override
  String get checking => 'Проверка…';

  @override
  String upToDate(Object version) {
    return 'WFM последней версии (v$version)';
  }

  @override
  String updateAvailable(Object version) {
    return 'Доступно обновление: $version';
  }

  @override
  String get checkFailed => 'Не удалось проверить обновления';

  @override
  String get viewRelease => 'Открыть релиз';

  @override
  String versionLabel(Object version) {
    return 'Версия $version';
  }

  @override
  String get never => 'никогда';

  @override
  String get justNow => 'только что';

  @override
  String minutesAgo(Object count) {
    return '$count мин. назад';
  }

  @override
  String hoursAgo(Object count) {
    return '$count ч. назад';
  }

  @override
  String daysAgo(Object count) {
    return '$count дн. назад';
  }

  @override
  String weeksAgo(Object count) {
    return '$count нед. назад';
  }

  @override
  String monthsAgo(Object count) {
    return '$count мес. назад';
  }

  @override
  String yearsAgo(Object count) {
    return '$count г. назад';
  }

  @override
  String get renderMode => 'Где рендерить';

  @override
  String get renderLowImpact => 'Режим низкой нагрузки';

  @override
  String get renderLowImpactHint =>
      'Использует меньше ядер процессора, чтобы компьютер оставался отзывчивым. Рендеринг займёт больше времени.';

  @override
  String get renderOnServer => 'Сервер';

  @override
  String get renderNameTaken => 'Имя уже занято';

  @override
  String renderNameTakenBody(Object name) {
    return 'Рендер с именем «$name» уже существует. Перезапись удалит старый рендер.';
  }

  @override
  String get overwrite => 'Перезаписать';

  @override
  String useOtherName(Object name) {
    return 'Использовать «$name»';
  }

  @override
  String get sequence => 'Секвенция';

  @override
  String get chooseSequence => 'Выберите секвенцию';

  @override
  String get matchSource => 'Как в исходнике';

  @override
  String get outputFormat => 'Формат';

  @override
  String get exportFormats => 'Форматы экспорта';

  @override
  String renderFormatsFor(Object node) {
    return 'Форматы экспорта для $node';
  }

  @override
  String get renderFormatsUnknown =>
      'Отчет о форматах экспорта пока недоступен.';

  @override
  String renderFormatsProbeError(Object error) {
    return 'Не удалось определить форматы экспорта: $error';
  }

  @override
  String renderFormatsAvailableCount(Object available, Object total) {
    return 'Доступно $available из $total форматов экспорта';
  }

  @override
  String get availableFormats => 'Доступно';

  @override
  String get unavailableFormats => 'Недоступно';

  @override
  String get renderFormatVideoAudio => 'Видео и аудио';

  @override
  String get renderFormatVideo => 'Видео';

  @override
  String get renderFormatAudio => 'Аудио';

  @override
  String get renderFormatImageSequence => 'Последовательность изображений';

  @override
  String get serverExportFormats => 'Серверные форматы экспорта';

  @override
  String renderServerFormatUnavailable(Object format) {
    return 'Ни один активный серверный узел рендеринга не сообщает о поддержке $format.';
  }

  @override
  String get exportRange => 'Диапазон';

  @override
  String get rangeEntire => 'Вся секвенция';

  @override
  String rangeEntireSequence(Object name) {
    return 'Вся секвенция: $name';
  }

  @override
  String get rangeInOut => 'Точки входа/выхода';

  @override
  String get rangeWorkArea => 'Рабочая область';

  @override
  String get rangeCustom => 'Свой диапазон';

  @override
  String get rangeStart => 'Начало (сек)';

  @override
  String get rangeEnd => 'Конец (сек)';

  @override
  String get rangeNeedTimes => 'Укажите начало и конец диапазона в секундах';

  @override
  String get renderAudio => 'Аудио';

  @override
  String get preset => 'Пресет (необязательно)';

  @override
  String get advancedOptions => 'Расширенные настройки';

  @override
  String get openInFilmcraftFirst =>
      'Откройте проект в FilmCraft хотя бы раз, чтобы его можно было отрендерить.';

  @override
  String get noSequences => 'В проекте нет секвенций для экспорта.';

  @override
  String get quality => 'Качество (0-100)';

  @override
  String get bitrateKbps => 'Битрейт (кбит/с)';

  @override
  String get crf => 'CRF';

  @override
  String get bitrateMode => 'Режим битрейта';

  @override
  String get audioCodec => 'Аудиокодек';

  @override
  String get flacLevel => 'Уровень FLAC';

  @override
  String get hardwareEncoding => 'Аппаратное кодирование';

  @override
  String get renderScale => 'Масштаб';

  @override
  String get loudnessLufs => 'Громкость (LUFS)';

  @override
  String get h264Profile => 'Профиль H.264';

  @override
  String get h264IntraOnly => 'H.264 только intra';

  @override
  String get proresProfile => 'Профиль ProRes';

  @override
  String get dnxProfile => 'Профиль DNx';

  @override
  String get apvProfile => 'Профиль APV';

  @override
  String get mxfVideoCodec => 'Видеокодек MXF';

  @override
  String get burnCaptions => 'Вжечь субтитры';

  @override
  String get alphaChannel => 'Альфа-канал';

  @override
  String get exrCompression => 'Сжатие EXR';

  @override
  String get captionSidecar => 'Файл субтитров';

  @override
  String get extraParams => 'Доп. параметры экспорта (JSON)';

  @override
  String get invalidJson => 'Неверный JSON';

  @override
  String get defaultOption => 'По умолчанию';

  @override
  String serverUnreachable(Object error) {
    return 'Не удаётся связаться с сервером: $error';
  }

  @override
  String get retry => 'Повторить';

  @override
  String get license => '';

  @override
  String get licenseAgpl => ' AGPL-3.0';

  @override
  String get viewOnGitlab => '  GitLab';

  @override
  String get loadMore => 'Загрузить ещё';

  @override
  String deleteRenderBody(Object name) {
    return 'Удалить запись рендера «$name»? Экспортированные файлы останутся в проекте.';
  }

  @override
  String get sessions => 'Сеансы';

  @override
  String get currentSession => 'Этот сеанс';

  @override
  String get revoke => 'Отозвать';

  @override
  String get revokeSessionBody => 'Завершить этот сеанс?';

  @override
  String sessionLastSeen(Object time) {
    return 'Активность $time';
  }

  @override
  String get readOnly => 'Только чтение';

  @override
  String get takeOver => 'Стать владельцем';

  @override
  String takeOverBody(Object name) {
    return 'Стать владельцем $name?';
  }

  @override
  String ownedBy(Object name) {
    return 'владелец $name';
  }

  @override
  String userProjects(Object name) {
    return 'Проекты: $name';
  }

  @override
  String get userProjectsEmpty => 'Проектов пока нет.';

  @override
  String get selectFiles => 'Выбрать';

  @override
  String get selectAll => 'Выбрать все';

  @override
  String get moveSelected => 'Переместить выбранное';

  @override
  String get deleteSelected => 'Удалить выбранное';

  @override
  String get downloadZip => 'Скачать zip';

  @override
  String get destFolder => 'Папка назначения';

  @override
  String selectedCount(Object n) {
    return 'Выбрано: $n';
  }

  @override
  String get changePhoto => 'Изменить фото';

  @override
  String get photoOptions => 'Действия с фото';

  @override
  String get removePhoto => 'Удалить фото';

  @override
  String get action => 'Действие';

  @override
  String get actor => 'Автор';

  @override
  String get from => 'От';

  @override
  String get to => 'До';

  @override
  String get applyFilters => 'Применить фильтры';

  @override
  String get clearFilters => 'Сбросить фильтры';

  @override
  String get chunkSize => 'Размер части загрузки';

  @override
  String get chunkSizeCustom => 'Свой размер…';

  @override
  String get chunkSizeMb => 'Размер в МБ';

  @override
  String get account => 'Аккаунт';

  @override
  String get invite => 'Приглашение';

  @override
  String get newInvite => 'Новое приглашение';

  @override
  String get inviteReady => 'Приглашение создано';

  @override
  String get inviteUrl => 'Ссылка-приглашение';

  @override
  String get inviteCode => 'Код приглашения';

  @override
  String get inviteEmail => 'Текст письма';

  @override
  String inviteEmailBody(Object url) {
    return 'Вас пригласили в WFM. Зарегистрируйтесь: $url';
  }

  @override
  String get copy => 'Копировать';

  @override
  String get copied => 'Скопировано';

  @override
  String get invites => 'Приглашения';

  @override
  String get used => 'Использовано';

  @override
  String get expired => 'Истекло';

  @override
  String get pending => 'Ожидает';

  @override
  String get usernameOptional => 'Имя пользователя (необязательно)';

  @override
  String get nameOptional => 'Имя (необязательно)';

  @override
  String get inviteSignup => 'Создайте свой аккаунт';

  @override
  String get signUp => 'Зарегистрироваться';

  @override
  String get confirmPassword => 'Подтвердите пароль';

  @override
  String get passwordsMismatch => 'Пароли не совпадают';

  @override
  String get revoked => 'Отозвано';

  @override
  String get share => 'Поделиться';

  @override
  String get shareProject => 'Поделиться проектом';

  @override
  String get send => 'Отправить';

  @override
  String get canView => 'Просмотр';

  @override
  String get canEdit => 'Редактирование';

  @override
  String get accepted => 'Принято';

  @override
  String get declined => 'Отклонено';

  @override
  String get accept => 'Принять';

  @override
  String get decline => 'Отклонить';

  @override
  String shareInviteFrom(Object level, Object user) {
    return 'Приглашение от $user · $level';
  }

  @override
  String get navShared => 'Мне открыли доступ';

  @override
  String get pendingInvites => 'Ожидающие приглашения';

  @override
  String get sharedProjects => 'Общие проекты';

  @override
  String get sharedWithYou => 'С вами поделились';

  @override
  String get studentProject => 'Проект ученика';

  @override
  String get noShares =>
      'С вами пока ничем не поделились. Проекты, которыми с вами поделятся, появятся здесь.';

  @override
  String get autoShares => 'Автодоступ';

  @override
  String get autoSharesHint =>
      'Эти люди автоматически приглашаются в каждый новый проект ваших учеников.';

  @override
  String get autoShareAdd => 'Добавить';

  @override
  String get quotaMb => 'Квота хранилища (МБ)';

  @override
  String get quotaMbHint => 'Оставьте пустым для безлимита';

  @override
  String storageUsed(Object used, Object quota) {
    return 'Использовано $used из $quota';
  }

  @override
  String get navNotifications => 'Уведомления';

  @override
  String get noNotifications => 'Пока нет уведомлений';

  @override
  String get noSessions => 'Нет сеансов.';

  @override
  String get markAllRead => 'Отметить все прочитанными';

  @override
  String get deleteAllNotifications => 'Удалить все';

  @override
  String get deleteAllNotificationsConfirm =>
      'Удалить все уведомления? Это действие нельзя отменить.';

  @override
  String get dismissNotification => 'Скрыть';

  @override
  String notifShareInvite(Object from, Object project) {
    return '$from пригласил(а) вас в $project';
  }

  @override
  String notifShareAuto(Object from, Object project) {
    return '$from поделился(ась) с вами проектом $project';
  }

  @override
  String notifShareAccepted(Object from, Object project) {
    return '$from принял(а) ваше приглашение в $project';
  }

  @override
  String notifShareDeclined(Object from, Object project) {
    return '$from отклонил(а) ваше приглашение в $project';
  }

  @override
  String notifRenderDone(Object name, Object project) {
    return 'Рендер завершён: $name в $project';
  }

  @override
  String notifRenderFailed(Object name, Object project) {
    return 'Рендер не удался: $name в $project';
  }

  @override
  String notifNodeOffline(Object name) {
    return 'Рендер-узел $name отключился';
  }

  @override
  String get shareLinks => 'Ссылки для просмотра';

  @override
  String get createLink => 'Создать ссылку';

  @override
  String get scopeProject => 'Весь проект';

  @override
  String get scopeRenders => 'Только рендеры';

  @override
  String get expiryNever => 'Без срока';

  @override
  String get expiryDay => '1 день';

  @override
  String get expiryWeek => '7 дней';

  @override
  String get expiryMonth => '30 дней';

  @override
  String linkExpires(Object when) {
    return 'Истекает $when';
  }

  @override
  String get linkEmpty => 'Нечего показать';

  @override
  String get linkRendersOnly => 'Только рендеры';

  @override
  String get duplicate => 'Дублировать';

  @override
  String get saveCopy => 'Сохранить копию';

  @override
  String get useTemplate => 'Использовать шаблон';

  @override
  String get template => 'Шаблон';

  @override
  String get markTemplate => 'Сделать шаблоном';

  @override
  String get unmarkTemplate => 'Убрать шаблон';

  @override
  String get projectDuplicated => 'Копия создана';

  @override
  String get projectPreloaded => 'Проект предзагружен';

  @override
  String get preloadBusy => 'Перед предзагрузкой закройте редактор.';

  @override
  String get projectGone => 'Этот проект больше не существует.';

  @override
  String get comments => 'Комментарии';

  @override
  String get noComments => 'Пока нет комментариев';

  @override
  String get writeComment => 'Написать комментарий';

  @override
  String get editComment => 'Изменить комментарий';

  @override
  String get edited => 'изменено';

  @override
  String get submitForReview => 'Отправить на проверку';

  @override
  String get withdrawSubmission => 'Отозвать отправку';

  @override
  String get markReviewed => 'Отметить проверенным';

  @override
  String get returnToDraft => 'Вернуть в черновик';

  @override
  String get statusSubmitted => 'Отправлено';

  @override
  String get statusReviewed => 'Проверено';

  @override
  String notifCoTeacher(Object from, Object name) {
    return '$from добавил(а) вас сопреподавателем класса «$name»';
  }

  @override
  String notifComment(Object from, Object project) {
    return '$from прокомментировал $project';
  }

  @override
  String notifSubmitted(Object from, Object project) {
    return '$from отправил $project на проверку';
  }

  @override
  String notifReviewed(Object from, Object project) {
    return '$from отметил $project проверенным';
  }

  @override
  String notifReturned(Object from, Object project) {
    return '$from вернул $project в черновик';
  }

  @override
  String get editors => 'Редакторы';

  @override
  String get filmcraftShortcuts => 'Горячие клавиши FilmCraft';

  @override
  String get scriptcraftShortcuts => 'Горячие клавиши ScriptCraft';

  @override
  String get deckcraftShortcuts => 'Горячие клавиши DeckCraft';

  @override
  String get searchShortcuts => 'Поиск действий';

  @override
  String get pressShortcut => 'Нажмите новое сочетание';

  @override
  String shortcutConflict(Object action) {
    return 'Уже используется: $action';
  }

  @override
  String get clearShortcut => 'Очистить';

  @override
  String get unbound => 'Не назначено';

  @override
  String get resetToDefault => 'Сбросить на умолчание';

  @override
  String get resetAllShortcuts => 'Сбросить все сочетания';

  @override
  String get resetAllShortcutsBody =>
      'Вернуть все сочетания к значениям по умолчанию?';

  @override
  String unsupportedUploadType(Object names) {
    return 'Тип файла не поддерживается: $names';
  }

  @override
  String get uploadFrom => 'Загрузить из';

  @override
  String get photoLibrary => 'Медиатека';

  @override
  String get browseFiles => 'Файлы';

  @override
  String get assign => '';

  @override
  String get assignProject => ' ';

  @override
  String get assignment => '';

  @override
  String get dueDate => ' ';

  @override
  String get noDueDate => ' ';

  @override
  String get allowWithdraw => '  ';

  @override
  String get maxSubmissions => '.  (0 =  )';

  @override
  String get hiddenFromStudents => '  ';

  @override
  String get lockedForStudents => '';

  @override
  String get submissions => ' ';

  @override
  String attemptsUsed(Object max, Object used) {
    return '$used  $max ';
  }

  @override
  String get overdue => '';

  @override
  String get unassign => ' ';

  @override
  String get unassignBody => '  ?     .';

  @override
  String get noStudents => '   ';

  @override
  String get lateSubmission => ' ';

  @override
  String get assignedToYou => 'Назначено вам';

  @override
  String get dueNow => 'срок вышел';

  @override
  String inMinutes(Object count) {
    return 'через $count мин.';
  }

  @override
  String inHours(Object count) {
    return 'через $count ч.';
  }

  @override
  String inDays(Object count) {
    return 'через $count дн.';
  }

  @override
  String get notStarted => 'Не начато';

  @override
  String get inProgress => 'В работе';

  @override
  String inviteUsedBy(Object name) {
    return 'Использован $name';
  }

  @override
  String get wipeAudit => 'Очистить журнал';

  @override
  String get wipeAuditBody =>
      'Удалить все записи этого журнала? Это действие нельзя отменить.';

  @override
  String get nodeSetupHint =>
      'Установите WFM на другой машине, создайте здесь ключ API рендера и запустите показанную команду. Узел опрашивает этот сервер на наличие задач рендеринга.';

  @override
  String get nodeGuide => 'Руководство';

  @override
  String get storage => 'Хранилище';

  @override
  String get storageMedia => 'Хранилище медиа';

  @override
  String get storageDatabase => 'База данных';

  @override
  String get storageNoUsers => 'Хранилище пока никем не используется.';

  @override
  String get storageResync => 'Синхронизировать узлы';

  @override
  String storageResyncDone(Object checked, Object copied) {
    return 'Проверено объектов: $checked, скопировано: $copied.';
  }

  @override
  String get openSubmissions => 'Открыть отправки';

  @override
  String get closeSubmissions => 'Закрыть отправки';

  @override
  String submitConfirmBody(Object name) {
    return 'Отправить $name на проверку?';
  }

  @override
  String get reply => 'Ответить';

  @override
  String replyingTo(Object name) {
    return 'Ответ $name';
  }

  @override
  String get writeReply => 'Написать ответ';

  @override
  String notifReply(Object from, Object project) {
    return '$from ответил вам в $project';
  }

  @override
  String get recentProjects => 'Недавние проекты';

  @override
  String get latestActivity => 'Последняя активность';

  @override
  String get connect => 'Подключить';

  @override
  String get connecting => 'Подключение…';

  @override
  String get connectSubtitle => 'Введите адрес сервера WFM вашей школы.';

  @override
  String get serverAddress => 'Адрес сервера';

  @override
  String get notAWfmServer =>
      'Не удалось подключиться к серверу WFM по этому адресу.';

  @override
  String get updateRequired => 'Требуется обновление';

  @override
  String updateRequiredBody(Object server, Object app) {
    return 'На сервере установлена версия WFM $server, а у приложения — $app. Обновите приложение, чтобы продолжить.';
  }

  @override
  String updateAutomatic(Object version) {
    return 'Идёт скачивание и проверка WFM $version. Приложение закроется и откроется снова, чтобы завершить обновление.';
  }

  @override
  String get updateWorking =>
      'Обновление подготавливается. Не закрывайте это окно.';

  @override
  String get updateReadyRestart =>
      'Обновление готово. WFM закроется, установит его и откроется снова.';

  @override
  String get updateAutomaticUnavailable =>
      'Автоматическое обновление недоступно для этой установки. Скачайте обновление вручную.';

  @override
  String get updateAutomaticFailed =>
      'Автоматическое обновление не удалось. Скачайте обновление вручную.';

  @override
  String updateNewerClientBody(Object server, Object app) {
    return 'На сервере установлена версия WFM $server, но приложение новее ($app). Новые приложения не могут подключаться к старым серверам. Обновите сервер или выберите другой сервер.';
  }

  @override
  String get downloadUpdate => 'Скачать обновление';

  @override
  String get checkAgain => 'Проверить снова';

  @override
  String get updateStillRequired =>
      'Версия приложения всё ещё не совпадает с версией сервера.';

  @override
  String get changeServer => 'Сменить сервер';

  @override
  String get editorsInBrowser => 'Открывать редакторы в браузере';

  @override
  String get editorsInBrowserHint =>
      'Открывать ScriptCraft и DeckCraft в браузере по умолчанию вместо окна приложения.';

  @override
  String get webEditorNoticeTitle => 'FilmCraft в браузере';

  @override
  String get webEditorNoticeBody =>
      'Веб-версия редактора может работать медленно на больших проектах. Для полной производительности установите бесплатное настольное приложение WFM со страницы «Загрузки».';

  @override
  String get webEditorNoticeOpen => 'Открыть в браузере';

  @override
  String get editPreparing => 'Подготовка проекта…';

  @override
  String get editLaunching => 'Запуск редактора…';

  @override
  String editPulling(Object done, Object total) {
    return 'Загрузка файлов проекта ($done из $total)';
  }

  @override
  String get editLockTitle => 'Проект редактируется';

  @override
  String editLockHeld(Object holder) {
    return '$holder сейчас редактирует этот проект. Перехватить редактирование?';
  }

  @override
  String get editLockLost =>
      'Блокировка редактирования потеряна. Откройте проект заново, чтобы продолжить синхронизацию.';

  @override
  String get editAlreadyOpen => 'Этот проект уже открыт в редакторе.';

  @override
  String get editDeclined => 'Проект заблокирован другим редактором.';

  @override
  String get editMissing =>
      'Нативный редактор не установлен в этом приложении.';

  @override
  String get autoShareInvites => 'Приглашения на автодоступ';

  @override
  String autoShareInviteFrom(Object who, Object level) {
    return '$who хочет автоматически делиться с вами новыми проектами ($level)';
  }

  @override
  String get activeAutoShares => 'Списки автодоступа';

  @override
  String autoShareActiveHint(Object who, Object level) {
    return 'Новые проекты $who и их учеников будут доступны вам ($level)';
  }

  @override
  String get leaveAutoShare => 'Выйти';

  @override
  String get leaveAutoShareConfirm =>
      'Выйти из этого списка автодоступа? Новые проекты перестанут быть доступны вам.';

  @override
  String get leaveShare => 'Выйти';

  @override
  String get leaveShareConfirm =>
      'Убрать этот общий проект из вашего списка? Владелец получит уведомление.';

  @override
  String get autoSharePending => 'Ожидает';

  @override
  String get autoShareAccepted => 'Принято';

  @override
  String get autoShareDeclined => 'Отклонено';

  @override
  String notifAutoShareInvite(Object from) {
    return '$from хочет автоматически делиться с вами своими проектами';
  }

  @override
  String notifAutoShareAccepted(Object from) {
    return '$from принял(а) ваше приглашение на автодоступ';
  }

  @override
  String notifAutoShareDeclined(Object from) {
    return '$from отклонил(а) ваше приглашение на автодоступ';
  }

  @override
  String notifShareLeft(Object from, Object project) {
    return '$from покинул(а) $project';
  }

  @override
  String get navAnnouncements => 'Объявления';

  @override
  String get newAnnouncement => 'Новое объявление';

  @override
  String get editAnnouncement => 'Изменить объявление';

  @override
  String get deleteAnnouncement => 'Удалить объявление';

  @override
  String get deleteAnnouncementConfirm =>
      'Удалить это объявление и все его комментарии?';

  @override
  String get announcementTitle => 'Заголовок';

  @override
  String get announcementBody => 'Текст объявления';

  @override
  String get markdownHint => 'Поддерживается разметка Markdown.';

  @override
  String get allowComments => 'Разрешить комментарии';

  @override
  String get allowReactions => 'Разрешить реакции';

  @override
  String get noAnnouncements => 'Пока нет объявлений.';

  @override
  String get addReaction => 'Добавить реакцию';

  @override
  String commentCount(Object count) {
    return 'Комментарии: $count';
  }

  @override
  String get commentsOff => 'Комментарии отключены';

  @override
  String get editedMark => 'изменено';

  @override
  String get deleteComment => 'Удалить комментарий';

  @override
  String get deleteCommentConfirm => 'Удалить этот комментарий?';

  @override
  String get confirmDeleteComment =>
      'Вы уверены, что хотите удалить этот комментарий?';

  @override
  String get edit => 'Изменить';

  @override
  String get post => 'Опубликовать';

  @override
  String notifAnnouncement(Object from, Object name) {
    return '$from опубликовал(а) объявление: $name';
  }

  @override
  String notifAnnComment(Object from, Object name) {
    return '$from прокомментировал(а) $name';
  }

  @override
  String get preferencesSection => 'Предпочтения';

  @override
  String get aboutSection => 'О программе';

  @override
  String get navDownloads => 'Загрузки';

  @override
  String downloadsIntro(Object tag) {
    return 'Скачайте приложения WFM ($tag). Настольная версия уже включает редакторы и вспомогательные утилиты.';
  }

  @override
  String downloadsDesktopPending(Object tag) {
    return 'Сборки WFM для компьютеров ($tag) пока недоступны. Обычно они появляются вскоре после выпуска. Проверьте позже.';
  }

  @override
  String get downloadsLinux => 'Linux';

  @override
  String get downloadsMacos => 'macOS';

  @override
  String get downloadsWindows => 'Windows';

  @override
  String get downloadsAndroid => 'Android';

  @override
  String get downloadsIos => 'iOS';

  @override
  String get downloadsChooseBuild => 'Выбрать сборку';

  @override
  String get renderWeb => 'Веб-рендер';

  @override
  String get unstable => 'нестабильно';

  @override
  String get renderWebUnstable =>
      'Веб-рендер выполняется в этой вкладке браузера. На больших проектах он нестабилен; не закрывайте вкладку до окончания рендера.';

  @override
  String get storageGate => 'Защита хранилища';

  @override
  String get storageGateHint =>
      'Отклонять загрузки и рендеры, когда свободное место ниже порога.';

  @override
  String get storageGateMode => 'Режим';

  @override
  String get storageGateOff => 'Выкл';

  @override
  String get storageGatePercent => 'Процент свободного';

  @override
  String get storageGateGb => 'Гигабайты свободно';

  @override
  String get storageGateBelowPercent => 'Блокировать ниже % свободного';

  @override
  String get storageGateBelowGb => 'Блокировать ниже ГБ свободного';

  @override
  String get storageGateQuota => 'Квота объектного пула (ГБ)';

  @override
  String get storageGateQuotaHint =>
      'Объектные хранилища не сообщают объём; процентный режим считается от этой квоты.';

  @override
  String storageFree(Object size) {
    return 'Свободно $size';
  }

  @override
  String storageGateThresholdPct(Object value) {
    return 'Блокирует загрузки и рендеры при свободном месте ниже $value%.';
  }

  @override
  String storageGateThresholdGb(Object value) {
    return 'Блокирует загрузки и рендеры при свободном месте ниже $value ГБ.';
  }

  @override
  String get storageGateTripped =>
      'Сработало: загрузки и рендеры сейчас заблокированы.';

  @override
  String storageGateQuotaLine(Object gb) {
    return 'Квота объектного пула $gb ГБ.';
  }

  @override
  String etaLeft(Object time) {
    return 'осталось $time';
  }

  @override
  String get renderNoNode => '   .     « »,     .';

  @override
  String get renderClient => '';

  @override
  String get renderClientNote => ' -   .';

  @override
  String get navLogs => ' ';

  @override
  String get logLevel => '';

  @override
  String get logAll => '';

  @override
  String get logError => '';

  @override
  String get logWarn => ' ';

  @override
  String get logInfo => '';

  @override
  String get logDebug => '';

  @override
  String get noLogs => '   ';

  @override
  String get search => '';

  @override
  String get localStorage => 'Локальное хранилище';

  @override
  String get localStorageEmpty =>
      'На этом устройстве нет локальных файлов проектов.';

  @override
  String localStorageUsing(Object size) {
    return 'Занято $size на этом устройстве';
  }

  @override
  String get localStorageUnknown => 'Неизвестный проект';

  @override
  String deleteLocalBody(Object name) {
    return 'Удалить локальные файлы «$name»? Проект на сервере сохранится.';
  }

  @override
  String get clearLocalStorage => 'Очистить всё';

  @override
  String get clearLocalBody =>
      'Удалить все локальные файлы проектов на этом устройстве? Проекты на сервере сохранятся.';

  @override
  String get teacherCascadeDisableTitle => 'Отключить учителя?';

  @override
  String get teacherCascadeEnableTitle => 'Включить учителя?';

  @override
  String teacherCascadeDisableBody(Object count) {
    return 'С этим учителем связано студенческих аккаунтов: $count.';
  }

  @override
  String teacherCascadeEnableBody(Object count) {
    return 'Студенческих аккаунтов, отключённых вместе с этим учителем: $count.';
  }

  @override
  String get teacherCascadeDisableOnly => 'Отключить только учителя';

  @override
  String get teacherCascadeEnableOnly => 'Включить только учителя';

  @override
  String teacherCascadeDisableAll(Object count) {
    return 'Отключить учителя и студенческие аккаунты ($count)';
  }

  @override
  String teacherCascadeEnableAll(Object count) {
    return 'Включить учителя и студенческие аккаунты ($count)';
  }

  @override
  String get streamerMode => 'Режим трансляции';

  @override
  String get streamerModeHint =>
      'Скрывать имена, аватары и личные данные при демонстрации экрана.';

  @override
  String hiddenUser(Object number) {
    return 'Пользователь $number';
  }

  @override
  String hiddenClass(Object number) {
    return 'Класс $number';
  }

  @override
  String hiddenDevice(Object number) {
    return 'Устройство $number';
  }

  @override
  String get hiddenText => 'Скрытый текст';

  @override
  String get proxiesSection => 'Прокси';

  @override
  String get proxiesHint =>
      'Копии видео в низком разрешении для более быстрого монтажа.';

  @override
  String get proxyJobs => 'Одновременных задач прокси';

  @override
  String get proxyPolicy => 'Воспроизведение медиа';

  @override
  String get proxyPolicyUser => 'На выбор пользователя';

  @override
  String get proxyPolicyForceProxy => 'Всегда прокси';

  @override
  String get proxyPolicyForceRaw => 'Всегда оригинал';

  @override
  String get proxyProcessing => 'Обработка';

  @override
  String get progress => 'Прогресс';

  @override
  String get progressEmpty => 'Пока нет этапов';

  @override
  String get progressEmptyBody =>
      'Начните со своего шаблона или создайте список для этого проекта.';

  @override
  String get useMyTemplate => 'Использовать мой шаблон';

  @override
  String get editStages => 'Изменить этапы';

  @override
  String get progressEditorTitle => 'Этапы прогресса';

  @override
  String get progressEditorHint =>
      'Один этап на строку. Для подзадач добавьте два пробела в начале.';

  @override
  String get progressStages => 'Этапы';

  @override
  String get progressTemplate => 'Шаблон прогресса проекта';

  @override
  String get progressTemplateEditorHint =>
      'Новые проекты начинаются с этих этапов. Один этап на строку; для подзадач добавьте два пробела.';

  @override
  String progressCount(Object done, Object total) {
    return 'Завершено: $done из $total';
  }

  @override
  String get progressTemplateHint =>
      'Выберите этапы, с которых начинаются новые проекты.';

  @override
  String get markRead => 'Отметить прочитанным';

  @override
  String get markUnread => 'Отметить непрочитанным';

  @override
  String get exportConflictTitle => 'Идёт экспорт';

  @override
  String exportConflictBody(Object name) {
    return '$name экспортируется. Нельзя одновременно редактировать и экспортировать.';
  }

  @override
  String get cancelExportOpen => 'Отменить экспорт и открыть';

  @override
  String get confirmNewPassword => 'Подтвердите новый пароль';

  @override
  String nodeDeletesIn(Object time) {
    return 'Удаление через $time';
  }

  @override
  String get proxyQueue => 'Очередь прокси';

  @override
  String proxyQueueCount(Object count) {
    return 'В работе: $count';
  }

  @override
  String get serverLogs => 'Журналы сервера';

  @override
  String get serverLogsHint =>
      'Сохранять диагностические журналы сервера для владельца.';

  @override
  String get localAutoClear => 'Автоочистка локального хранилища';

  @override
  String get localAutoClearHint =>
      'Удалять неиспользуемые копии проектов после выбранного срока. Проекты с несинхронизированными изменениями сохраняются.';

  @override
  String get localAutoClearAge => 'Удалять копии, не использовавшиеся';

  @override
  String localAgeDays(Object count) {
    return '$count дн.';
  }

  @override
  String get youTube => 'YouTube';

  @override
  String get youTubeSettingsHint =>
      'Подключите аккаунт, чтобы загружать готовые рендеры.';

  @override
  String get youTubeNotConfigured =>
      'Загрузка в YouTube не настроена на этом сервере.';

  @override
  String get youTubeNotConnected =>
      'Подключите аккаунт YouTube, чтобы включить загрузку.';

  @override
  String get youTubeConnected => 'Подключено';

  @override
  String youTubeConnectedAs(Object channel) {
    return 'Подключено как $channel';
  }

  @override
  String youTubeAccountsConnected(Object count) {
    return 'Подключено аккаунтов: $count';
  }

  @override
  String get youTubeAddAccount => 'Добавить аккаунт';

  @override
  String get youTubeUnnamedAccount => 'Аккаунт YouTube';

  @override
  String get youTubeAccount => 'Аккаунт';

  @override
  String get youTubeLoadError => 'Не удалось загрузить подключение YouTube.';

  @override
  String get youTubeDisconnect => 'Отключить';

  @override
  String get youTubeUpload => 'Загрузить в YouTube';

  @override
  String get youTubeEditVideo => 'Редактировать видео';

  @override
  String get youTubeCopyLink => 'Скопировать ссылку';

  @override
  String get youTubeVideoUpdated => 'Видео YouTube обновлено';

  @override
  String get youTubeTitle => 'Название';

  @override
  String get youTubeTitleRequired => 'Введите название.';

  @override
  String get youTubeDescription => 'Описание';

  @override
  String get youTubePrivacy => 'Конфиденциальность';

  @override
  String get youTubePrivacyPrivate => 'Личное';

  @override
  String get youTubePrivacyUnlisted => 'По ссылке';

  @override
  String get youTubePrivacyPublic => 'Открытое';

  @override
  String get youTubeUploadStarted => 'Загрузка в YouTube поставлена в очередь';

  @override
  String get youTubeStatusQueued => 'В очереди YouTube';

  @override
  String get youTubeStatusUploading => 'Загружается в YouTube';

  @override
  String get youTubeStatusProcessing => 'Обрабатывается в YouTube';

  @override
  String get youTubeStatusPublished => 'Опубликовано в YouTube';

  @override
  String get youTubeStatusFailed => 'Ошибка загрузки в YouTube';

  @override
  String get youTubeReconnect => 'Переподключить YouTube';

  @override
  String get youTubeErrorAuth =>
      'Авторизация YouTube истекла. Подключите аккаунт снова.';

  @override
  String get youTubeErrorQuota =>
      'Квота загрузок YouTube исчерпана. Попробуйте позже.';

  @override
  String get youTubeErrorMetadata => 'YouTube отклонил сведения о видео.';

  @override
  String get youTubeErrorNetwork =>
      'Загрузка прервана. Она продолжится автоматически.';

  @override
  String get youTubeErrorExport =>
      'Экспортированного файла больше нет в проекте.';

  @override
  String get youTubeErrorUnsupported =>
      'Этот тип экспорта нельзя загрузить в YouTube.';

  @override
  String get youTubeThumbnail => 'Миниатюра';

  @override
  String get youTubeThumbnailNone => 'Пользовательская миниатюра не выбрана';

  @override
  String get youTubeThumbnailCurrent =>
      'Пользовательская миниатюра установлена';

  @override
  String get youTubeThumbnailLocal => 'Локальный файл';

  @override
  String get youTubeThumbnailProject => 'Файл проекта';

  @override
  String get youTubeThumbnailInvalid =>
      'Выберите изображение PNG или JPEG размером не более 2 МБ.';

  @override
  String get youTubeThumbnailPickerTitle => 'Выберите изображение проекта';

  @override
  String get youTubeThumbnailSearch => 'Поиск изображений';

  @override
  String get youTubeThumbnailEmpty =>
      'В этом проекте нет изображений PNG или JPEG';

  @override
  String get youTubeErrorThumbnail =>
      'Не удалось загрузить миниатюру. Выберите изображение PNG или JPEG размером не более 2 МБ.';

  @override
  String get youTubeErrorApi =>
      'Не удалось загрузить видео в YouTube. Попробуйте позже.';

  @override
  String get uploadWhere => 'Куда загрузить';

  @override
  String get uploadedTo => 'Загружено в';

  @override
  String get chooseDestinations => 'Выберите аккаунты.';

  @override
  String providerNotReady(String name) {
    return 'Загрузка в $name пока недоступна.';
  }

  @override
  String get uploadStarted => 'Загрузка поставлена в очередь';

  @override
  String get videoUpdated => 'Видео обновлено';

  @override
  String get youTubeShorts => 'YouTube Shorts';

  @override
  String get tikTok => 'TikTok';

  @override
  String get instagram => 'Instagram';

  @override
  String get roleStudent => 'Ученик';

  @override
  String get roleModerator => 'Модератор';

  @override
  String get roleTeacher => 'Учитель';

  @override
  String get roleAdministrator => 'Администратор';

  @override
  String get roleOwner => 'Владелец';

  @override
  String get needsReview => 'Нужна проверка';

  @override
  String get approveFinalCut => 'Утвердить финальный монтаж';

  @override
  String get navPublishing => 'Публикация';

  @override
  String get finalCut => 'Финальный монтаж';

  @override
  String get finalCutApproved => 'Финал одобрен';

  @override
  String get markFinalCut => 'Отметить как финальный монтаж';

  @override
  String get removeFinalCut => 'Снять отметку финального монтажа';

  @override
  String removeFinalCutBody(String name) {
    return 'Снять отметку финального монтажа с «$name»?';
  }

  @override
  String finalCutConfirmBody(String name) {
    return 'Отметить «$name» как финальный монтаж?';
  }

  @override
  String get noReviewItems => 'Ничего не ждёт проверки';

  @override
  String get noClass => 'Без класса';

  @override
  String get noExportsToSend =>
      'Экспортов пока нет. Сначала выполните рендеринг проекта.';

  @override
  String notifFinalCut(String from, String project) {
    return '$from отметил(а) $project как финальный монтаж';
  }

  @override
  String notifFinalApproved(String from, String project) {
    return '$from одобрил(а) финальный монтаж $project';
  }

  @override
  String notifFinalReturned(String from, String project) {
    return '$from вернул(а) финальный монтаж $project';
  }

  @override
  String get navVideos => 'Видео';

  @override
  String get showOnWfm => 'Показывать в WFM';

  @override
  String get showOnWfmHint =>
      'Люди на этом сервере смогут найти и посмотреть его. Нужна конфиденциальность YouTube «по ссылке» или «открытое».';

  @override
  String get searchVideos => 'Поиск видео';

  @override
  String get noVideos => 'Пока нет видео';

  @override
  String get noVideosFound => 'По вашему запросу ничего не найдено';

  @override
  String get noYourVideos => 'Вы ещё не загрузили видео';

  @override
  String get watchVideo => 'Смотреть видео';

  @override
  String get openInYouTube => 'Открыть в YouTube';

  @override
  String get videoPlaybackExternal =>
      'Откройте проигрыватель YouTube, чтобы посмотреть это видео.';

  @override
  String get videoShownOnWfm => 'Показывается в WFM';

  @override
  String get videoHiddenOnWfm => 'Скрыто в WFM';

  @override
  String get videoVisibilityUpdated => 'Видимость видео обновлена';

  @override
  String get videoPrivateShareHint =>
      'Чтобы показать это видео, выберите конфиденциальность YouTube «по ссылке» или «открытое».';

  @override
  String get contentProvider => 'Платформа';

  @override
  String get contentAllProviders => 'Все платформы';

  @override
  String get contentAllAccounts => 'Все аккаунты';

  @override
  String get contentEmpty => 'Пока нет контента';

  @override
  String get contentEmptyHint =>
      'Подключите аккаунт платформы в настройках и обновите.';

  @override
  String get contentNoMatches => 'Нет контента по этим фильтрам';

  @override
  String get contentExternal => 'Загружено вне WFM';

  @override
  String get viewOnPlatform => 'Открыть на платформе';

  @override
  String get reupload => 'Повторно загрузить';

  @override
  String get experimentalSection => 'Экспериментальные функции';

  @override
  String get nativeFilmcraftIpadOS => 'Нативный FilmCraft для iPadOS';

  @override
  String get nativeFilmcraftIpadOSHint =>
      'Использовать встроенный нативный редактор на iPad. После изменения откройте редактор заново.';

  @override
  String get nativeFilmcraftIOS => 'Нативный FilmCraft для iOS';

  @override
  String get nativeFilmcraftIOSHint =>
      'Использовать встроенный нативный редактор на iPhone. Эта раскладка экспериментальная.';

  @override
  String get reuploadVideo => 'Повторная загрузка видео';
}
