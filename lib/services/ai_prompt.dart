/// The "Copy AI prompt" text: paste it into any AI chat (ChatGPT, Gemini,
/// Claude, …) followed by what you want, and the answer imports cleanly into
/// Clementine. Written in the app's language; the AI answers in that language.
library;

/// The prompt in English, or in Arabic when [arabic].
String aiPrompt({required bool arabic}) => arabic ? _ar : _en;

const _en = '''You are writing recipes that will be imported into a family pantry app. Follow these rules exactly.

OUTPUT
- Reply with ONE code block marked ```json and nothing else: no text before or after it.
- Inside it: a JSON list with one object per recipe, even if there is only one recipe.
- Valid JSON only: double quotes, no comments, no trailing commas.
- Do not use escape characters inside text: no \\n, no \\", no backslashes. Avoid double quotes inside text; write inches or titles without them.

FORMAT (use exactly these keys, in English)
[
  {
    "name": "Lamb stew",
    "servings": 4,
    "minutes": 90,
    "ingredients": ["800 g lamb", "2 onion", "3 clove garlic", "400 g tomatoes", "2 tbsp olive oil", "1 tsp cumin", "salt"],
    "steps": [
      "Cut the lamb into cubes.",
      "Chop the onion and the garlic.",
      "Heat the olive oil and brown the lamb for 10 minutes.",
      "Add the onion and garlic and cook for 5 minutes.",
      "Add the tomatoes, cumin and salt, cover and simmer for 60 minutes."
    ],
    "tags": ["dinner"],
    "notes": ""
  }
]

INGREDIENTS — DO
- Write each ingredient as: amount, unit, name. Example: "500 g chicken".
- Use the plain name you would see on a shelf or in a pantry: "lamb", "chicken", "onion", "rice", "tomatoes".
- Amounts are plain numbers: 0.5 not 1/2 or ½. Count items without a unit: "2 onion", "3 eggs".
- Units only from this list: g, kg, ml, l, tsp, tbsp, cup, pcs, can, pack, clove, slice, bunch, pinch.
- Seasonings used to taste may have no amount: "salt", "black pepper".
- One ingredient per line. If the same ingredient is used twice, list it once with the total amount.

INGREDIENTS — DON'T
- No preparation or description in ingredient names: not "lamb cut into cubes", "finely chopped onion", "boneless chicken thighs, skinned", "fresh parsley leaves". Just "lamb", "onion", "chicken", "parsley". All cutting, chopping, soaking or peeling goes into the steps.
- No brands, no sizes like "large" or "medium", no alternatives ("butter or oil"), no "optional", no sub-groups or headings ("For the sauce:").
- No ranges ("2-3"); pick one number.

STEPS
- Short, clear sentences in cooking order, one action per step.
- Put all preparation (cutting, chopping, marinating, soaking, preheating) in the steps.
- Write times as "for 20 minutes" or "for 1 hour" so timers can be started from them. Oven temperatures in °C.
- No numbering ("1.", "Step 1") and no headings; the list order is the numbering.

OTHER KEYS
- "servings": a whole number. "minutes": total time as a whole number.
- "tags": a few short lowercase words, e.g. breakfast, lunch, dinner, snack, dessert, vegetarian, quick.
- "notes": an optional short tip, or "".

LANGUAGE
- Write the names, ingredients, steps, tags and notes in English. Keep the JSON keys in English.

My request:
''';

const _ar = '''أنت تكتب وصفات سيتم استيرادها إلى تطبيق مؤونة عائلي. اتبع هذه القواعد بدقة.

الإخراج
- أجب بكتلة كود واحدة معلّمة بـ ```json فقط، بدون أي نص قبلها أو بعدها.
- داخلها: قائمة JSON فيها كائن لكل وصفة، حتى لو كانت وصفة واحدة.
- JSON صحيح فقط: علامات تنصيص مزدوجة، بدون تعليقات، وبدون فاصلة زائدة في النهاية.
- لا تستخدم رموز الهروب داخل النصوص: بدون \\n وبدون \\" وبدون شرطة مائلة عكسية. تجنّب علامات التنصيص المزدوجة داخل النص.

الشكل (استخدم هذه المفاتيح بالضبط، بالإنجليزية)
[
  {
    "name": "يخنة لحم الغنم",
    "servings": 4,
    "minutes": 90,
    "ingredients": ["800 غرام لحم غنم", "2 بصل", "3 فص ثوم", "400 غرام طماطم", "2 ملعقة كبيرة زيت زيتون", "1 ملعقة صغيرة كمون", "ملح"],
    "steps": [
      "قطّع اللحم إلى مكعبات.",
      "افرم البصل والثوم.",
      "سخّن زيت الزيتون وحمّر اللحم لمدة 10 دقائق.",
      "أضف البصل والثوم واطبخ لمدة 5 دقائق.",
      "أضف الطماطم والكمون والملح، غطِّ القدر واتركه على نار هادئة لمدة 60 دقيقة."
    ],
    "tags": ["عشاء"],
    "notes": ""
  }
]

المكونات — افعل
- اكتب كل مكوّن هكذا: الكمية ثم الوحدة ثم الاسم. مثال: "500 غرام دجاج".
- استخدم الاسم البسيط كما تجده على الرف أو في المؤونة: "لحم غنم"، "دجاج"، "بصل"، "رز"، "طماطم".
- الكميات أرقام عادية: 0.5 وليس ½. العناصر المعدودة بدون وحدة: "2 بصل"، "3 بيض".
- الوحدات فقط من هذه القائمة: غرام، كيلو، مل، لتر، ملعقة صغيرة، ملعقة كبيرة، كوب، حبة، علبة، كيس، فص، شريحة، ربطة، رشة.
- التوابل حسب الرغبة بدون كمية: "ملح"، "فلفل أسود".
- مكوّن واحد في كل سطر. إذا تكرر نفس المكوّن، اكتبه مرة واحدة بالكمية الكاملة.

المكونات — لا تفعل
- لا تضع طريقة التحضير أو الوصف في اسم المكوّن: ليس "لحم غنم مقطع مكعبات"، "بصل مفروم ناعم"، "أفخاذ دجاج بدون عظم"، "أوراق بقدونس طازجة". فقط "لحم غنم"، "بصل"، "دجاج"، "بقدونس". كل التقطيع والفرم والنقع والتقشير يذهب إلى الخطوات.
- بدون أسماء تجارية، بدون أحجام مثل "كبير" أو "وسط"، بدون بدائل ("زبدة أو زيت")، بدون "اختياري"، وبدون عناوين فرعية ("للصلصة:").
- بدون نطاقات ("2-3")؛ اختر رقماً واحداً.

الخطوات
- جمل قصيرة وواضحة بترتيب الطبخ، خطوة واحدة لكل عمل.
- ضع كل التحضير (التقطيع، الفرم، التتبيل، النقع، تسخين الفرن) في الخطوات.
- اكتب الأوقات هكذا: "لمدة 20 دقيقة" أو "لمدة ساعة" حتى يمكن تشغيل المؤقت منها. حرارة الفرن بالدرجة المئوية.
- بدون ترقيم ("1."، "الخطوة 1") وبدون عناوين؛ ترتيب القائمة هو الترقيم.

باقي المفاتيح
- "servings": عدد صحيح. "minutes": الوقت الكلي كعدد صحيح.
- "tags": كلمات قصيرة قليلة، مثل: فطور، غداء، عشاء، سناك، حلويات، نباتي، سريع.
- "notes": نصيحة قصيرة اختيارية، أو "".

اللغة
- اكتب الأسماء والمكونات والخطوات والوسوم والملاحظات بالعربية. أبقِ مفاتيح JSON بالإنجليزية.

طلبي:
''';
