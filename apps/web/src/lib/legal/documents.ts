/**
 * The privacy policy and the terms of use shown in the app (GET /api/v1/legal)
 * and on the public /privacy and /terms pages. Uzbek, plain paragraphs; a
 * paragraph starting with "• " is a list item.
 *
 * The owner's fourth version (2027-01-01), which the owner reports their lawyer
 * has read and approved. How the texts change: docs/release/legal-update.md.
 */
import { LEGAL_DRAFT, LEGAL_EFFECTIVE_DATE, LEGAL_VERSION } from './version'

export type LegalDocumentId = 'privacy' | 'terms'

export interface LegalSection {
  heading: string
  paragraphs: string[]
}

export interface LegalDocument {
  id: LegalDocumentId
  title: string
  sections: LegalSection[]
}

const PRIVACY: LegalDocument = {
  id: 'privacy',
  title: 'Maxfiylik siyosati',
  sections: [
    {
      heading: '1. Ma’lumotlaringizni kim qayta ishlaydi',
      paragraphs: [
        'Lookly mobil ilovasi va lookly.uz veb-saytini Lookly egasi taqdim etadi. U shaxsga doir ma’lumotlar bazasining mulkdori va operatori. Aloqa uchun: support@lookly.uz. Ushbu hujjatda u “biz”, ilova va sayt esa “Lookly” deb yuritiladi.',
        'Ushbu siyosat qanday ma’lumot yig‘ishimiz, undan nima uchun foydalanishimiz, kimga berishimiz, qancha saqlashimiz va sizning huquqlaringizni tushuntiradi.',
      ],
    },
    {
      heading: '2. Qanday ma’lumotlarni yig‘amiz',
      paragraphs: [
        'Siz beradigan ma’lumotlar',
        '• Hisob: telefon raqamingiz yoki email manzilingiz (ikkalasi ham bo‘lishi mumkin) va ixtiyoriy ismingiz. Ilovaga parol bilan emas, bir martalik kod bilan kirasiz.',
        '• Telegram: Telegram orqali kirsangiz yoki uni hisobingizga ulasangiz, Telegram’dagi raqamli identifikatoringiz, ulangan vaqti va tanlagan bildirishnomalaringiz. Kirishda botga telefon raqamingizni o‘zingiz ulashasiz. Botga yozganingizda Telegram bizga ismingiz va foydalanuvchi nomingizni ham yuboradi, lekin ularni saqlamaymiz.',
        '• Tug‘ilgan sana: kiritish majburiy. Undan 18 yoshga to‘lganingizni tekshirish uchun foydalanamiz. U boshqa foydalanuvchilarga ko‘rsatilmaydi va sun’iy intellekt (AI) xizmatlariga yuborilmaydi.',
        '• Profil va uslub: siz tanlagan kiyim yo‘nalishi (ayollar yoki erkaklar), bichim, uslub va rang afzalliklari, ilova tili.',
        '• Garderob: siz yuklagan kiyim rasmlari va ularning kichiklashtirilgan nusxalari, AI aniqlagan va siz tuzatgan belgilar: toifa, rang, mavsum va boshqalar. Rasmda boshqa odam yoki uni tanitadigan belgi tasodifan ko‘rinishi mumkin. Bunday rasmni yuklashdan oldin yuzlar va shaxsiy ma’lumotlarni qirqib tashlang yoki yashiring.',
        '• Xariddan oldingi tekshiruv (“Olishga arziydimi?”): do‘kondagi kiyimning siz yuborgan rasmi yoki skrinshoti, aniqlangan belgilari va tekshiruv natijasi. Skrinshotda ism, manzil, telefon yoki karta ma’lumotlari ko‘rinmasligiga e’tibor bering.',
        '• Obrazlar: saqlagan obrazlaringiz, ularning nomlari, baholaringiz, kalendardagi rejalaringiz va “Kiydim” belgilari.',
        '• Stilist suhbatlari: stilistga yozgan xabarlaringiz va unga berilgan javoblar.',
        '• Shikoyatlar: AI javobi yoki obraz izohi haqida shikoyat yuborsangiz, tanlagan sababingiz, ixtiyoriy izohingiz, vaqti va shikoyat qilingan matnning nusxasi saqlanadi. Shikoyat stilist javobi haqida bo‘lsa, o‘sha javobga sabab bo‘lgan xabaringiz ham saqlanadi.',
        '• Murojaatlar: bizga email orqali yozgan xatlaringiz.',
        'Ilovadan foydalanishda hosil bo‘ladigan ma’lumotlar',
        '• Tasdiqlash kodlari: SMS yoki email orqali yuboriladigan kodning o‘zi saqlanmaydi, faqat uni tekshirish uchun shifrlangan izi saqlanadi. SMS kod 5 daqiqa, email kod 10 daqiqa amal qiladi. Kod yozuvi va u so‘ralgan IP manzil suiiste’molni aniqlash uchun kod muddati tugaganidan keyin bir kun saqlanadi, so‘ng o‘chiriladi. Telegram boti yuborgan kod 5 daqiqa amal qiladi.',
        '• Joylashuv: ob-havo uchun ruxsat bersangiz, taxminiy joylashuvingiz (taxminan 1 km gacha yaxlitlanadi) yoki siz tanlagan shahar. Joylashuv serverda hisobingizga bog‘lab saqlanmaydi. Istisno: Telegram’da ertalabki obraz xabarini yoqsangiz, tanlagan shahringiz u yoqilgan paytda serverda saqlanadi. Joylashuvni fon rejimida kuzatmaymiz.',
        '• Obraz so‘rovlari: qachon va qaysi tadbir uchun obraz so‘raganingiz va nechta variant ko‘rsatilgani. Stilist tanlovi va izohi taxminan bir kun saqlanadi, keyin o‘chiriladi. Siz saqlagan obrazning izohi va shikoyat qilingan matn bundan mustasno.',
        '• Faollik kunlari: ilovadan qaysi kunlari foydalanganingiz. Umumiy statistika uchun ishlatiladi va 62 kun saqlanadi.',
        '• Kirish sessiyalari: qurilma nomi, ilova yoki brauzer turi, kirish vaqti.',
        '• IP manzil: suiiste’molni cheklash uchun qisqa muddat, maxfiy kalit bilan xeshlangan ko‘rinishda ishlatiladi. Kod so‘ralgandagi yozuv yuqorida ko‘rsatilgan.',
        '• Xizmat jurnallari: so‘rov turi, vaqti, natijasi va hisobingizning ichki raqami. Jurnallarga xabarlaringiz, rasmlaringiz, kodlar, email manzilingiz va to‘liq telefon raqamingiz yozilmaydi. Bajarilmagan so‘rov haqidagi texnik yozuvda IP manzil bo‘lishi mumkin.',
        '• Xatolar haqidagi hisobotlar: xato turi va matni, ilova va tizim versiyasi, ochiq ekran. Hisobotdan email manzillari, telefon raqamlari va maxfiy kalitlar olib tashlanadi, u hisobingizga bog‘lanmaydi va 90 kun saqlanadi.',
        'To‘lov kartasi ma’lumotlarini, kontaktlaringizni, telefoningizdagi SMS xabarlarni va aniq (GPS) joylashuvingizni yig‘maymiz. Selfi so‘ramaymiz, yuzni tanish yoki yuz orqali shaxsni aniqlash funksiyasi yo‘q. Ilovada reklama va marketing analitikasi vositalari yo‘q. Android’dagi Google ML Kit’ning texnik ko‘rsatkichlari haqida 5-bo‘limda yozilgan.',
      ],
    },
    {
      heading: '3. Ma’lumotlardan nima uchun foydalanamiz',
      paragraphs: [
        '• Xizmatni ko‘rsatish: kiyimlaringizni tahlil qilish, obraz tavsiya qilish, stilist javoblari, xariddan oldingi tekshiruv va ob-havoga moslash.',
        '• Hisob xavfsizligi: kirishni tekshirish, telefon yoki emailni tasdiqlash, suiiste’molni aniqlash va cheklash.',
        '• Yosh talabi: kiritilgan tug‘ilgan sana bo‘yicha 18 yoshga to‘lmaganlarni ro‘yxatdan o‘tkazmaslik.',
        '• Xizmat sifati: xatolarni tuzatish, umumiy statistika (masalan, bir kunda nechta odam ilovadan foydalangani; u faollik kunlaridan hisoblanadi va faqat umumiy sonlar ko‘rinishida ko‘riladi), AI so‘rovlarining texnik ko‘rsatkichlari. Bu ko‘rsatkichlarda shaxsiy kontent bo‘lmaydi.',
        '• Shikoyatlarni ko‘rib chiqish: zararli yoki noto‘g‘ri AI natijalarini administrator tekshirishi va stilist ishidagi xatolarni tuzatish. Shikoyatlar AI modellarini o‘qitish uchun ishlatilmaydi.',
        '• Qonun talablarini bajarish va murojaatlaringizga javob berish.',
        'Ma’lumotlaringizni sotmaymiz, reklama uchun ishlatmaymiz va ular asosida siz uchun yuridik oqibat keltirib chiqaradigan avtomatik qaror qabul qilmaymiz.',
      ],
    },
    {
      heading: '4. Qayta ishlash asosi va roziligingiz',
      paragraphs: [
        'Ma’lumotlaringizni roziligingiz, siz bilan tuzilgan shartnomani (Foydalanish shartlarini) bajarish va qonun talablari asosida qayta ishlaymiz. Roziliklar alohida so‘raladi:',
        '• Ro‘yxatdan o‘tishda: Foydalanish shartlarini qabul qilish va ushbu siyosat bilan tanishganingiz.',
        '• AI ishlatilishidan oldin, birinchi alohida belgi bilan: kiyim rasmlaringiz, garderob va uslub ma’lumotlaringiz hamda stilistga yozganlaringiz AI xizmatida qayta ishlanishi.',
        '• AI ishlatilishidan oldin, ikkinchi alohida belgi bilan: shu ma’lumotlar O‘zbekistondan tashqaridagi serverlarga yuborilishi.',
        'AI uchun ikkala rozilik ham kerak. Bittasi bo‘lmasa, kiyim qo‘shish, xariddan oldingi tekshiruv va stilist ishlamaydi, obrazlar AI’siz tanlanadi. Har bir rozilikning turi, matn versiyasi, berilgan va qaytarib olingan vaqti hisobingizga bog‘lab saqlanadi.',
        'Har bir AI roziligini istalgan vaqtda ilovada alohida qaytarib olishingiz mumkin: Profil → Roziliklar. Shundan keyin AI xizmatiga yangi ma’lumot yuborilmaydi. Garderobingiz, saqlangan obrazlaringiz va suhbatlaringiz o‘zingiz o‘chirguningizcha qoladi. Ilgari yuborilgan ma’lumotni qaytarib bo‘lmaydi, u xizmat ko‘rsatuvchida 5-bo‘limda yozilgan muddatgacha saqlanishi mumkin.',
        'Telegram’ni ulash ixtiyoriy. Ulaganingizdan keyin yangi qurilmadan kirish va Premium haqidagi xizmat xabarlari yoqilgan bo‘ladi. Kiyim tahlili va ertalabki obraz xabarlari o‘zingiz yoqsangizgina keladi. Har birini Profil → Telegram bo‘limida o‘chirishingiz yoki Telegram’ni butunlay uzishingiz mumkin.',
        'Foydalanish shartlari va ushbu siyosatga bergan roziligingizni qaytarib olish uchun hisobingizni o‘chiring yoki support@lookly.uz ga yozing. Joylashuv, kamera va rasmlarga ruxsatni telefon sozlamalarida bekor qilish mumkin.',
      ],
    },
    {
      heading: '5. Ma’lumotlar kimga beriladi',
      paragraphs: [
        'Ma’lumotlarni faqat xizmatni ko‘rsatish uchun zarur hajmda quyidagi xizmat ko‘rsatuvchilarga beramiz:',
        '• OpenAI (AQSH), garderob va xariddan oldingi tekshiruv rasmlarini tahlil qilish. Rasm yuborishdan oldin qayta kodlanadi, undan suratga olingan joy va qurilma haqidagi yashirin ma’lumotlar (EXIF, GPS) olib tashlanadi. Fayl nomi yuborilmaydi.',
        '• OpenAI (AQSH), stilist javoblari va obraz izohlari. Unga xabaringiz va shu suhbatning oxirgi xabarlari, kiyimlaringizning belgilari (masalan, “qora, jinsi shim, kuz”), uslub va rang afzalliklaringiz, ob-havo ko‘rsatkichlari va tadbir yuboriladi.',
        '• Open-Meteo, ob-havo. So‘rovni bizning serverimiz yuboradi, unda faqat yaxlitlangan koordinatalar bo‘ladi. IP manzilingiz Open-Meteo’ga berilmaydi.',
        '• sms.onlinegroup.uz, SMS kodlar. Unga telefon raqamingiz va kod matni beriladi.',
        '• Telegram (serverlari chet elda), kirish kodlari va bildirishnomalar. Faqat o‘zingiz Telegram orqali kirsangiz yoki uni hisobingizga ulasangiz ishlatiladi. Raqamingizni botga o‘zingiz yuborasiz. Xabarlarda xizmatga oid qisqa matn, vaqt, Premium muddati yoki kiyimlar soni bo‘ladi, rasm, ism, email yoki telefon raqami yuborilmaydi. Ertalabki obraz xabarini yoqsangiz, kiyim nomlari (masalan, “oq futbolka”), siz tanlagan shahar va ob-havo yuboriladi.',
        '• Pochta xizmati, kod va xavfsizlik xatlari. Email orqali kod so‘rasangiz yoki hisobingizga kirish usuli o‘zgarsa ishlatiladi. Unga email manzilingiz va xat matni (tasdiqlash kodi yoki o‘zgarish haqidagi xabar, unda yangi raqam yoki email qisman yashiriladi) beriladi.',
        '• Hosting provayderi (O‘zbekiston), serverlar.',
        '• Cloudflare (AQSH), zaxira nusxalar ombori. Nusxalar unga shifrlangan holda yuboriladi, ochish kaliti Cloudflare’da bo‘lmaydi. Kiyim rasmlaringiz ishchi holatda o‘z serverimizda turadi.',
        'OpenAI’ga ismingiz, email manzilingiz, telefon raqamingiz, tug‘ilgan sanangiz va hisobingizning ichki raqami yuborilmaydi. Stilistga yozgan matningiz esa o‘zgarishsiz yuboriladi, shuning uchun unda o‘zingiz yoki boshqa odamlar haqidagi maxfiy ma’lumotlarni yozmang. Rasmning o‘zida odam yuzi yoki yozuv ko‘rinsa, u ham rasm bilan birga ketadi.',
        'OpenAI’ning API shartlariga ko‘ra, bu ma’lumotlar odatda uning modellarini o‘qitish uchun ishlatilmaydi. So‘rovlarni javoblar tarixida saqlamaslikni so‘raymiz. Shunga qaramay, suiiste’molni aniqlash jurnallarida so‘rov va javob mazmuni odatda 30 kungacha, qonun talab qilsa, uzoqroq saqlanishi mumkin.',
        'Android telefonda kiyim rasmining foni qurilmaning o‘zida Google ML Kit yordamida olib tashlanadi. Rasm bunda Google’ga yuborilmaydi. Lekin Google bu vositaning texnik diagnostika va foydalanish ko‘rsatkichlarini, masalan, qurilma modeli, tizim va ilova versiyasi, ishlash vaqtini olishi mumkin. iPhone’da bu ishni Apple’ning qurilmadagi vositasi bajaradi.',
        'Ma’lumotlarni davlat organlariga faqat qonunda belgilangan hollarda va tartibda beramiz.',
      ],
    },
    {
      heading: '6. Ma’lumotlar qayerda saqlanadi va chet elga uzatilishi',
      paragraphs: [
        'Ma’lumotlaringiz O‘zbekiston Respublikasi hududidagi serverlarda saqlanadi. 5-bo‘limda ko‘rsatilgan ayrim xizmat ko‘rsatuvchilar O‘zbekistondan tashqarida joylashgan, shu sababli ma’lumotlarning o‘sha yerda ko‘rsatilgan qismi chet elga uzatiladi.',
        'Uzatish O‘zbekiston Respublikasining “Shaxsga doir ma’lumotlar to‘g‘risida”gi Qonuni talablariga muvofiq amalga oshiriladi. AI uchun chet elga yuborishga rozilik 4-bo‘limda ko‘rsatilganidek alohida so‘raladi.',
      ],
    },
    {
      heading: '7. Saqlash muddatlari',
      paragraphs: [
        '• Hisob, profil, Telegram ulanishi, garderob, obrazlar, stilist suhbatlari: hisobingiz mavjud bo‘lguncha yoki o‘zingiz o‘chirguningizcha.',
        '• Tasdiqlash kodi yozuvi va so‘ralgan IP manzil: kod muddati tugaganidan keyin 1 kun.',
        '• Xariddan oldingi tekshiruv va uning rasmi: ko‘pi bilan 7 kun, oldinroq o‘chirsangiz, o‘sha paytgacha.',
        '• Tugagan kirish sessiyalari: tugaganidan keyin 30 kun.',
        '• Faollik kunlari: 62 kun, umumiy statistika uchun.',
        '• Xatolar haqidagi hisobotlar: 90 kun.',
        '• Shikoyatlar: ko‘rib chiqilgandan keyin 1 yil yoki hisob o‘chirilguncha, qaysi biri oldin bo‘lsa.',
        '• Administratorlar amallari jurnali: 2 yil.',
        '• Xizmat jurnallari: hajmi cheklangan, yangi yozuvlar eng eskilarini o‘chirib boradi.',
        '• Zaxira nusxalar: 6 oygacha.',
        'Kiyim, obraz va xariddan oldingi tekshiruvni istalgan vaqtda alohida o‘chirishingiz mumkin. Stilist suhbatlarini hozircha alohida o‘chirib bo‘lmaydi, ular hisob bilan birga o‘chiriladi.',
      ],
    },
    {
      heading: '8. Hisobni o‘chirish',
      paragraphs: [
        'Hisobingizni ilovada o‘chirishingiz mumkin: Profil → Hisobni o‘chirish. Ilovasiz o‘chirish tartibi lookly.uz/delete-account sahifasida yozilgan, bunday so‘rov 7 kun ichida bajariladi.',
        'Hisob o‘chirilganda ma’lumotlaringiz, rasmlaringiz va shikoyatlaringiz ishchi tizimdan o‘chiriladi, Telegram ulanishi uziladi va bot xabarlari to‘xtaydi. Quyidagilar vaqtincha qoladi:',
        '• Zaxira nusxalardagi ma’lumotlar: nusxa muddati tugaguncha, 6 oygacha. Nusxalar shifrlangan, ularga kirish cheklangan va faqat tizimni tiklash uchun ishlatiladi. Nusxadan tiklash kerak bo‘lsa, nusxa olinganidan keyin o‘chirilgani aniqlangan hisoblarni qayta o‘chiramiz.',
        '• Administratorlar amallari jurnali: administrator hisobingiz bilan amal bajargan bo‘lsa (hisob kartasini ochish, cheklash, cheklovni olish, o‘chirish, shikoyatni ko‘rib chiqish), bu yozuv email manzilingiz yoki telefon raqamingiz bilan 2 yil saqlanadi. Bu xavfsizlik va hisobdorlik uchun zarur.',
        '• OpenAI jurnallaridagi ma’lumotlar: 5-bo‘limda yozilgan muddatgacha.',
      ],
    },
    {
      heading: '9. Ma’lumotlarni kim ko‘ra oladi',
      paragraphs: [
        'Boshqa foydalanuvchilar garderobingiz, obrazlaringiz va suhbatlaringizni ko‘rmaydi. O‘zingiz ulashgan obraz rasmi bundan mustasno.',
        'Administratorlarning boshqaruv panelida rasmlaringiz, kiyimlaringiz va stilist suhbatlaringiz ko‘rsatilmaydi. Yagona istisno: siz shikoyat yuborsangiz, vakolatli administrator shikoyatdagi matnni ko‘radi va bu amal jurnalga yoziladi.',
        'Serverga texnik xizmat ko‘rsatadigan vakolatli shaxs nosozlikni tuzatish yoki zaxira nusxadan tiklash paytida ma’lumotlarga texnik jihatdan kira olishi mumkin. Bunday kirishga faqat shu maqsadda va zarur hajmda yo‘l qo‘yiladi.',
      ],
    },
    {
      heading: '10. Huquqlaringiz',
      paragraphs: [
        'Siz quyidagi huquqlarga egasiz:',
        '• ma’lumotlaringiz qayta ishlanayotganini bilish va ularning nusxasini so‘rash;',
        '• noto‘g‘ri yoki eskirgan ma’lumotni tuzatish, buni ko‘p hollarda ilovaning o‘zida qilish mumkin;',
        '• ma’lumotlarni qayta ishlashni to‘xtatishni yoki ularni o‘chirishni talab qilish;',
        '• rozilikni qaytarib olish;',
        '• vakolatli davlat organiga yoki sudga murojaat qilish.',
        'So‘rovni hisobingizga bog‘langan email manzilidan support@lookly.uz ga yuboring. Hisobingiz faqat telefon raqamiga bog‘langan bo‘lsa, xatda shu raqamni yozing. Raqam sizniki ekanini ilovaga shu raqam va SMS kod bilan kirib tasdiqlashingizni so‘raymiz. Pasport yoki ID-karta nusxasini so‘ramaymiz.',
        'So‘rovingiz bo‘yicha ma’lumotni 3 kun ichida o‘zgartiramiz yoki to‘ldiramiz, noto‘g‘riligi aniqlangan ma’lumotni esa darhol tuzatamiz. Ma’lumotlaringiz qayta ishlanishi haqida axborot berishni rad etsak, sababini 10 kun ichida yozma bildiramiz. Boshqa so‘rovlarga 15 kun ichida javob beramiz.',
      ],
    },
    {
      heading: '11. Yosh chegarasi',
      paragraphs: [
        'Lookly faqat 18 yoshga to‘lgan shaxslar uchun mo‘ljallangan. Kiritilgan tug‘ilgan sana foydalanuvchi 18 yoshga to‘lmaganini ko‘rsatsa, uni ro‘yxatdan o‘tkazmaymiz. Biz 18 yoshga to‘lmaganlardan ataylab ma’lumot yig‘maymiz.',
        'Tug‘ilgan sanani foydalanuvchining o‘zi ma’lum qiladi, uni hujjat bilan tekshirmaymiz. Yosh noto‘g‘ri ko‘rsatilgani haqida asosli xabar olsak, hisobni vaqtincha cheklaymiz, AI’ga ma’lumot yuborishni to‘xtatamiz va foydalanuvchidan izoh so‘raymiz.',
        'Foydalanuvchi 18 yoshga to‘lmagani tasdiqlansa, hisobini va ma’lumotlarini o‘chiramiz. Faqat qonun saqlashni talab qiladigan eng kam yozuv va 8-bo‘limda aytilgan zaxira nusxalar hamda jurnal yozuvlari o‘z muddatigacha qoladi. Ota-ona yoki boshqa qonuniy vakil farzandi ro‘yxatdan o‘tganini bilsa, support@lookly.uz ga yozishi mumkin.',
      ],
    },
    {
      heading: '12. Xavfsizlik',
      paragraphs: [
        '• Ma’lumotlar ilova va server o‘rtasida shifrlangan (HTTPS) holda uzatiladi.',
        '• Rasmlaringiz faqat sizga, qisqa muddat amal qiladigan imzolangan havolalar orqali ko‘rsatiladi.',
        '• Tasdiqlash kodlari ochiq holda saqlanmaydi, zaxira nusxalar shifrlanadi.',
        '• Administratorlar ikki bosqichli tasdiqlash bilan kiradi va ularning amallari jurnalga yoziladi.',
        'Hech bir tizim mutlaq xavfsiz emas. Ma’lumotlar xavfsizligi buzilgan deb gumon qilsak, hodisani tekshiramiz, ko‘lamini aniqlaymiz va zarur kirishlarni yopamiz. Vakolatli davlat organini va bunga daxldor foydalanuvchilarni qonunda belgilangan tartibda xabardor qilamiz. Chet elga uzatishda ma’lumot sizib chiqsa, Vazirlar Mahkamasining 415-son qarorida belgilangan muddatlarga rioya qilamiz.',
      ],
    },
    {
      heading: '13. Siyosatdagi o‘zgarishlar',
      paragraphs: [
        'Siyosat o‘zgarsa, yangi matn va kuchga kirish sanasini lookly.uz/privacy sahifasida va ilovada e’lon qilamiz. Quyidagi hollarda ilova orqali qayta rozilik so‘raymiz:',
        '• yangi turdagi ma’lumot yig‘ila boshlasa;',
        '• ma’lumotdan foydalanish maqsadi o‘zgarsa;',
        '• ma’lumot yangi turdagi xizmat ko‘rsatuvchiga yoki yangi davlatga uzatilsa;',
        '• saqlash muddati uzaysa yoki huquqlaringiz o‘zgarsa.',
      ],
    },
    {
      heading: '14. Aloqa',
      paragraphs: [
        'support@lookly.uz',
      ],
    },
  ],
}

const TERMS: LegalDocument = {
  id: 'terms',
  title: 'Foydalanish shartlari',
  sections: [
    {
      heading: '1. Shartnoma haqida',
      paragraphs: [
        'Ushbu shartlar siz va Lookly egasi (keyingi o‘rinlarda “biz”) o‘rtasidagi shartnoma hisoblanadi. Ro‘yxatdan o‘tishda tegishli belgini qo‘yib, siz ushbu shartlarni qabul qilasiz va Maxfiylik siyosati bilan tanishganingizni tasdiqlaysiz. Bu belgi AI’da qayta ishlash va chet elga yuborish roziliklarining o‘rnini bosmaydi, ular alohida so‘raladi.',
      ],
    },
    {
      heading: '2. Xizmat haqida',
      paragraphs: [
        'Lookly garderobingizdagi kiyimlar asosida obraz tavsiya qiluvchi va AI stilist bilan suhbatlashish imkonini beruvchi ilova. Tavsiyalar maslahat xarakterida.',
        'Xizmatni rivojlantiramiz, shuning uchun ayrim funksiyalar qo‘shilishi, o‘zgarishi yoki vaqtincha to‘xtatilishi mumkin. Texnik ishlar paytida xizmat ishlamay turishi mumkin. Muhim o‘zgarishlar haqida oldindan xabar beramiz. Bu band pullik xizmat uchun to‘laganingizdan keyingi qonuniy huquqlaringizni cheklamaydi.',
      ],
    },
    {
      heading: '3. Kim foydalanishi mumkin',
      paragraphs: [
        'Lookly’dan faqat 18 yoshga to‘lgan shaxslar foydalanishi mumkin. Ro‘yxatdan o‘tishda haqiqiy tug‘ilgan sanangizni kiritasiz.',
        '18 yoshga to‘lmagan shaxs noto‘g‘ri sana kiritib ro‘yxatdan o‘tgani ma’lum bo‘lsa, hisobni cheklaymiz va o‘chiramiz.',
      ],
    },
    {
      heading: '4. Hisobingiz',
      paragraphs: [
        '• Hisobga telefon raqami, email manzili yoki Telegram orqali kirish mumkin. Faqat o‘zingizga tegishli raqam, email va Telegram hisobidan foydalaning, ma’lumotlarni to‘g‘ri kiriting. Telegram orqali kirish va Telegram xabarlarini sozlash alohida amallardir.',
        '• Tasdiqlash kodlarini hech kimga bermang. Biz ularni sizdan hech qachon so‘ramaymiz.',
        '• Hisobingizga begona shaxs kirgan deb gumon qilsangiz, support@lookly.uz ga yozing.',
        '• Kirish ma’lumotlarini o‘zingiz boshqalarga berganingiz oqibatida hisobingizda bajarilgan harakatlar uchun o‘zingiz javob berasiz.',
      ],
    },
    {
      heading: '5. Siz yuklaydigan kontent',
      paragraphs: [
        'Faqat o‘zingizga tegishli yoki yuklashga huquqingiz bor rasmlarni yuklang. Boshqa odamlarning yuzi yoki shaxsiy ma’lumotlari ko‘ringan rasmlarni yuklamang, ularni avval qirqib tashlang yoki yashiring. Voyaga yetmaganlarning rasmlarini, noqonuniy yoki haqoratli kontentni yuklash taqiqlanadi.',
        'Rasmlaringiz va matnlaringiz sizniki bo‘lib qoladi. Siz bizga ularni saqlash, kichraytirish, texnik qayta ishlash va Maxfiylik siyosatida ko‘rsatilgan xizmat ko‘rsatuvchilarga uzatishga ruxsat berasiz. Bu ruxsat faqat xizmatni ko‘rsatish, shikoyatni ko‘rib chiqish va xavfsizlik uchun. Kontentingizni reklamada yoki AI modellarini o‘qitishda ishlatmaymiz. Ruxsat kontent yoki hisob o‘chirilganda tugaydi, zaxira nusxalar o‘z muddati tugaguncha saqlanadi.',
      ],
    },
    {
      heading: '6. Sun’iy intellekt (AI) haqida',
      paragraphs: [
        '• AI tahlili va tavsiyalari xato bo‘lishi mumkin. Kiyim belgilarini tekshiring va kerak bo‘lsa tuzating. AI natijasi asosida siz uchun yuridik oqibat keltirib chiqaradigan qaror qabul qilinmaydi.',
        '• “Olishga arziydimi?” natijasi maslahat, xolos. Kiyimning asl brend ekanini, sifatini, narxi maqbulligini va o‘lchami mosligini kafolatlamaymiz. Xarid qarorini o‘zingiz qabul qilasiz.',
        '• Stilist javoblari kafolatlangan professional stilist xulosasi emas. Ular tibbiy, psixologik, yuridik yoki moliyaviy maslahat o‘rnini ham bosmaydi.',
        '• AI funksiyalarida kunlik foydalanish limitlari bor. Amaldagi limitlar ilovada ko‘rsatiladi va o‘zgarishi mumkin.',
        '• Noto‘g‘ri yoki nomaqbul natijani ilovadagi “Shikoyat qilish” orqali xabar qiling. Bunda shikoyat qilingan matn va stilist javobi bo‘lsa, unga sabab bo‘lgan xabaringiz bizga yuboriladi va uni administrator, ya’ni inson ko‘rib chiqadi.',
      ],
    },
    {
      heading: '7. Taqiqlangan harakatlar',
      paragraphs: [
        'Quyidagilar taqiqlanadi:',
        '• xizmat ishini buzish yoki himoyasini chetlab o‘tishga urinish;',
        '• boshqa foydalanuvchilarning rasmlari va ma’lumotlariga kirishga yoki ularni ruxsatsiz olishga urinish;',
        '• boshqa shaxslarning mualliflik yoki boshqa huquqlarini buzadigan kontent yuklash;',
        '• ommaviy avtomatlashtirilgan so‘rovlar yuborish yoki limitlarni chetlab o‘tish;',
        '• AI’dan noqonuniy, haqoratli yoki boshqa shaxsga zarar yetkazadigan kontent yaratish uchun foydalanish;',
        '• xizmatdan qonunga zid maqsadda foydalanish.',
      ],
    },
    {
      heading: '8. Ilovaga bo‘lgan huquqlar',
      paragraphs: [
        'Lookly nomi, logotipi, dizayni va dasturiy ta’minotiga bo‘lgan huquqlar bizga yoki tegishli huquq egalariga tegishli. Sizga ilovadan shaxsiy, notijorat maqsadda foydalanish huquqi beriladi. Bu huquqni boshqa shaxsga o‘tkazib bo‘lmaydi.',
      ],
    },
    {
      heading: '9. To‘lovlar',
      paragraphs: [
        'Hozirda Lookly’dan foydalanish bepul. Pullik imkoniyatlar joriy etilsa, ularning narxi va shartlarini oldindan e’lon qilamiz. Sizning aniq roziligingizsiz pul yechilmaydi.',
      ],
    },
    {
      heading: '10. Hisobni o‘chirish va cheklash',
      paragraphs: [
        'Hisobingizni istalgan vaqtda ilovada o‘chirishingiz mumkin: Profil → Hisobni o‘chirish. O‘chirilgan hisobni tiklab bo‘lmaydi.',
        '7-bo‘limdagi taqiqlar buzilsa, yosh talabi bajarilmasa yoki hisob xavfsizligiga tahdid bo‘lsa, hisobni cheklashimiz mumkin. Xavfsizlikka tahdid, firibgarlik, boshqalarning huquqlarini buzish yoki noqonuniy foydalanishda cheklov darhol qo‘llanadi. Boshqa holatlarda, imkon qadar, avval ogohlantiramiz.',
        'Cheklov sababini support@lookly.uz orqali so‘rashingiz va 30 kun ichida qarorni qayta ko‘rib chiqishni talab qilishingiz mumkin. Murojaatni avtomatik tizim emas, inson 10 kun ichida ko‘rib chiqadi. Hisobni butunlay o‘chirish og‘ir yoki takroriy qoidabuzarlikda qo‘llanadi.',
      ],
    },
    {
      heading: '11. Javobgarlik',
      paragraphs: [
        'Xizmatni uzluksiz va xavfsiz ishlatish uchun oqilona choralarni ko‘ramiz, lekin uning doimo uzilishsiz yoki xatosiz ishlashiga kafolat bermaymiz.',
        'AI yaratgan tavsiyalar taxminiy bo‘lib, har doim ham ehtiyojingizga to‘liq mos kelmasligi mumkin. Biz majburiyatlarimizni O‘zbekiston Respublikasi qonunchiligiga muvofiq bajaramiz va qonunda belgilangan javobgarlikdan ozod bo‘lmaymiz. AI xato qilishi mumkinligi bizni ma’lumotlaringizni himoya qilish va xizmatni lozim darajada ko‘rsatish majburiyatidan ozod qilmaydi.',
        'Ushbu shartlardagi hech bir band iste’molchining qonun bilan berilgan va shartnoma bilan cheklab bo‘lmaydigan huquqlarini cheklamaydi.',
      ],
    },
    {
      heading: '12. Shartlardagi o‘zgarishlar',
      paragraphs: [
        'Shartlar o‘zgarsa, yangi matn va kuchga kirish sanasini lookly.uz/terms sahifasida va ilovada e’lon qilamiz. Muhim o‘zgarishlarda ilova orqali qayta rozilik so‘raymiz. Yangi shartlarga rozi bo‘lmasangiz, hisobingizni o‘chirishingiz mumkin.',
      ],
    },
    {
      heading: '13. Qo‘llaniladigan qonun va nizolar',
      paragraphs: [
        'Ushbu shartlarga O‘zbekiston Respublikasi qonunchiligi qo‘llaniladi. Nizolarni avval muzokara yo‘li bilan hal qilishga harakat qilamiz. Kelishuvga erishilmasa, nizo qonunchilikda belgilangan hududiy va protsessual qoidalar bo‘yicha vakolatli sudda ko‘riladi. Bu band iste’molchining qonunda belgilangan sudga murojaat qilish huquqini cheklamaydi.',
      ],
    },
    {
      heading: '14. Aloqa',
      paragraphs: [
        'support@lookly.uz',
      ],
    },
  ],
}

export const LEGAL_DOCUMENTS: readonly LegalDocument[] = [PRIVACY, TERMS]

export function legalDocument(id: LegalDocumentId): LegalDocument {
  return id === 'privacy' ? PRIVACY : TERMS
}

/** The GET /api/v1/legal body. */
export function legalBundle() {
  return { version: LEGAL_VERSION, effectiveDate: LEGAL_EFFECTIVE_DATE, draft: LEGAL_DRAFT, documents: [...LEGAL_DOCUMENTS] }
}
