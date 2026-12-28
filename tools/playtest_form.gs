/**
 * Skyfare playtest feedback form (Ukrainian), build 0.6.
 *
 * How to use:
 * 1. Open https://script.google.com while signed in to your Google account -> "New project".
 * 2. Delete the sample code, paste this whole file, press Save.
 * 3. Pick the function "createPlaytestForm" at the top and press Run. Allow access when Google asks
 *    (the script only creates a form in your own Google Drive).
 * 4. Open "Execution log": it prints two links. The "send" link goes to the playtesters;
 *    the "edit" link is for you (answers are on the "Responses" tab there).
 * Running it again makes a second, separate form.
 */

var SCALE = ['1 — дуже погано', '2', '3', '4', '5 — чудово', 'Не пробував(-ла)'];

function createPlaytestForm() {
  var form = FormApp.create('Skyfare 0.6 — відгук тестувальника');
  form.setDescription(
    'Дякуємо, що граєте в Skyfare! Це рання тестова версія: графіка, звук і баланс ще зміняться, ' +
    'тому нам важлива саме ваша чесна думка.\n\n' +
    'Як грати: запустіть гру, у меню відкрийте «Як грати» → «Почати навчання» (6 коротких уроків), ' +
    'потім почніть «Кар\'єру» й спробуйте протриматися кілька ігрових днів. Вистачить 1–2 годин.\n\n' +
    'Заповнюйте форму одразу після гри, поки враження свіжі. Більшість питань необов\'язкові: ' +
    'пропускайте те, чого не пробували. Ім\'я та пошту ми не збираємо, якщо ви самі їх не вкажете.');
  form.setProgressBar(true);
  form.setCollectEmail(false);
  form.setAllowResponseEdits(true);
  form.setConfirmationMessage('Дякуємо! Ваш відгук дуже допоможе зробити гру кращою.');

  // ---------- 1. About you ----------
  form.addPageBreakItem().setTitle('Про вас і ваш комп\'ютер');

  form.addTextItem().setTitle('Ім\'я або нікнейм (необов\'язково)')
    .setHelpText('Щоб ми могли уточнити деталі, якщо щось незрозуміло.');

  form.addMultipleChoiceItem().setTitle('Як часто ви граєте у відеоігри?')
    .setChoiceValues(['Майже щодня', 'Кілька разів на тиждень', 'Кілька разів на місяць', 'Рідко'])
    .setRequired(true);

  form.addCheckboxItem().setTitle('У що з цього ви грали?')
    .setChoiceValues(['Cloudpunk', 'Crazy Taxi', 'Серія GTA', 'Euro Truck / American Truck Simulator',
      'Taxi Life', 'Papers, Please', 'Авіасимулятори', 'Нічого з цього'])
    .showOtherOption(true);

  form.addMultipleChoiceItem().setTitle('Скільки часу ви загалом грали в Skyfare?')
    .setChoiceValues(['Менше 30 хвилин', '30–60 хвилин', '1–2 години', 'Більше 2 годин'])
    .setRequired(true);

  form.addMultipleChoiceItem().setTitle('Якою мовою ви грали?')
    .setChoiceValues(['Українська', 'English', 'Русский']);

  form.addMultipleChoiceItem().setTitle('Чим ви керували?')
    .setChoiceValues(['Клавіатура', 'Геймпад', 'І тим, і тим']);

  form.addMultipleChoiceItem().setTitle('Наскільки плавно йшла гра?')
    .setChoiceValues(['Плавно весь час', 'Іноді підгальмовувала', 'Часто гальмувала', 'Майже неможливо грати'])
    .setRequired(true);

  form.addTextItem().setTitle('Ваша відеокарта і процесор (якщо знаєте)')
    .setHelpText('Наприклад: GTX 1060, Ryzen 5 3600. Або просто «ноутбук 2019 року».');

  // ---------- 2. Tutorial ----------
  form.addPageBreakItem().setTitle('Навчання');

  form.addMultipleChoiceItem().setTitle('Чи пройшли ви навчання?')
    .setChoiceValues(['Так, усі 6 уроків', 'Частково', 'Пропустив(-ла) одразу'])
    .setRequired(true);

  form.addScaleItem().setTitle('Наскільки зрозуміло навчання пояснює гру?')
    .setBounds(1, 5).setLabels('Нічого не зрозуміло', 'Усе зрозуміло');

  form.addParagraphTextItem().setTitle('Де ви застрягли або не зрозуміли, що робити?')
    .setHelpText('Номер уроку і що саме сталося.');

  // ---------- 3. Flight ----------
  form.addPageBreakItem().setTitle('Політ і керування');

  form.addGridItem().setTitle('Оцініть')
    .setRows(['Керування загалом', 'Відчуття швидкості й ваги машини', 'Поворот на 90° (A/D)',
      'Зсув убік і підйом/спуск', 'Камера', 'Дзеркало заднього виду (M)', 'Інтерфейс на екрані: чи все легко знайти'])
    .setColumns(SCALE);

  form.addParagraphTextItem().setTitle('Що в польоті дратувало або було незручно?');

  // ---------- 4. Rides and money ----------
  form.addPageBreakItem().setTitle('Поїздки і гроші');

  form.addGridItem().setTitle('Оцініть')
    .setRows(['Вибір замовлень у телефоні Farewell', 'Навігатор: лінія маршруту і підказки',
      'Сценки посадки й висадки пасажира', 'Оплата, чайові й рейтинг: чи чесно',
      'Оренда $600 щоранку: тиск грошей', 'Банк SMOGBANK у телефоні'])
    .setColumns(SCALE);

  form.addTextItem().setTitle('Скільки ігрових днів ви протрималися в кар\'єрі?');

  form.addMultipleChoiceItem().setTitle('Як закінчилася ваша кар\'єра?')
    .setChoiceValues(['Ще граю / не закінчилася', 'Звільнили (борги чи низький рейтинг)',
      'Посадили у в\'язницю', 'Вийшов(-ла) на пенсію ($100 000)', 'Кинув(-ла) сам(-а)']);

  form.addScaleItem().setTitle('Поїздки на 5-й день так само цікаві, як на 1-й?')
    .setBounds(1, 5).setLabels('Набридли', 'Досі цікаво');

  // ---------- 5. Smog and sonar ----------
  form.addPageBreakItem().setTitle('Смог і сонар')
    .setHelpText('Смог — нижній шар міста, де нічого не видно. Сонар — червоне кільце на клавіші R.');

  form.addGridItem().setTitle('Оцініть')
    .setRows(['Атмосфера в смогу', 'Сонар', 'Поїздки в смог (вдвічі дорожчі)', 'Небезпека: перешкоди й аварії'])
    .setColumns(SCALE);

  form.addMultipleChoiceItem().setTitle('Політ у смогу для вас був…')
    .setChoiceValues(['Надто складним, уникав(-ла) його', 'Напруженим, але цікавим', 'Занадто легким', 'Не літав(-ла) туди']);

  // ---------- 6. Needs ----------
  form.addPageBreakItem().setTitle('Пальне, голод, втома, лють');

  form.addGridItem().setTitle('Оцініть')
    .setRows(['Пальне (на висоті витрачається швидше)', 'Голод', 'Втома і сон', 'Лють і дихання (V)',
      'Заправки, локшинні й капсульні готелі', 'Пошкодження машини і ремонт', 'Кімната водія вдома'])
    .setColumns(SCALE);

  form.addScaleItem().setTitle('Ці потреби — це…')
    .setBounds(1, 5).setLabels('Нудна рутина', 'Цікаві рішення');

  // ---------- 7. Police ----------
  form.addPageBreakItem().setTitle('Поліція (Небесний патруль)');

  form.addCheckboxItem().setTitle('Що з вами траплялося?')
    .setChoiceValues(['Зупинка і штраф', 'Хабар', 'Втеча від зупинки', 'Погоня', 'Відірвався(-лася) в смогу',
      'Арешт і штрафмайданчик', 'В\'язниця (кінець кар\'єри)', 'Поліцію не зустрічав(-ла)']);

  form.addGridItem().setTitle('Оцініть')
    .setRows(['Зупинки (заплатити / хабар / втекти)', 'Погоні', 'Сценки «вас загубили» й арешту'])
    .setColumns(SCALE);

  form.addMultipleChoiceItem().setTitle('Поліція з\'являлася…')
    .setChoiceValues(['Занадто часто', 'Якраз', 'Занадто рідко', 'Не знаю']);

  // ---------- 8. World and sound ----------
  form.addPageBreakItem().setTitle('Світ і звук');

  form.addGridItem().setTitle('Оцініть')
    .setRows(['Вигляд міста', 'Трафік у Трасах', 'Корона (верхній шар)', 'Передмістя і пляж на півдні',
      'Звук машини', 'Звуки міста', 'Голоси (поліція, водій)'])
    .setColumns(SCALE);

  form.addParagraphTextItem().setTitle('Який звук був надто гучним, дратував або його бракувало?');

  form.addMultipleChoiceItem().setTitle('Ви пробували «Творчий режим» (свої правила)?')
    .setChoiceValues(['Так, сподобався', 'Так, не зацікавив', 'Ні']);

  // ---------- 9. Overall ----------
  form.addPageBreakItem().setTitle('Загалом');

  form.addScaleItem().setTitle('Загальна оцінка гри зараз')
    .setBounds(1, 10).setLabels('Погано', 'Чудово').setRequired(true);

  form.addParagraphTextItem().setTitle('Три речі, які сподобалися найбільше').setRequired(true);

  form.addParagraphTextItem().setTitle('Три речі, які найбільше дратували або здавалися зламаними').setRequired(true);

  form.addParagraphTextItem().setTitle('Коли вам ставало нудно?');

  form.addParagraphTextItem().setTitle('Баги')
    .setHelpText('Що ви робили → що сталося → що мало статися. Скриншот чи відео можна надіслати окремо.');

  form.addMultipleChoiceItem().setTitle('Якби гра вийшла в Steam, ви б…')
    .setChoiceValues(['Купив(-ла) б одразу', 'Додав(-ла) б у список бажаного', 'Можливо, після відгуків', 'Ні'])
    .setRequired(true);

  form.addMultipleChoiceItem().setTitle('Скільки, на вашу думку, варто платити за повну гру?')
    .setChoiceValues(['До $5', '$5–10', '$10–15', '$15–20', 'Більше $20']);

  form.addParagraphTextItem().setTitle('Що ще хочете сказати?');

  // Newer Google accounts create forms unpublished; publish it if the API supports it.
  try { if (form.setPublished) form.setPublished(true); } catch (e) { Logger.log('Publish it by hand: ' + e); }

  Logger.log('Send this link to playtesters: ' + form.getPublishedUrl());
  Logger.log('Edit the form / see answers: ' + form.getEditUrl());
}
