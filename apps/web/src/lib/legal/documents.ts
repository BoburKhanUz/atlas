/**
 * The privacy policy and the terms of use shown in the app (GET /api/v1/legal)
 * and on the public /privacy and /terms pages. Uzbek, plain paragraphs; a
 * paragraph starting with "• " is a list item.
 *
 * DRAFT (LEGAL_DRAFT): written from the actual data flows (docs/ai/privacy.md)
 * for counsel to review. Counsel fills the [bracketed] placeholders, decides
 * the open points (hosting location under the Law on Personal Data, Article
 * 27-1; cross-border transfers to the AI providers; whether the minimum age
 * of 13 (owner decision, 2026-12-03) and the registration box as the
 * parent's consent for users of 13 to 17 meet Uzbek law), then LEGAL_DRAFT becomes false and LEGAL_VERSION changes.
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
      heading: 'Kim ma’lumotlaringizni qayta ishlaydi',
      paragraphs: [
        'Lookly ilovasi va xizmatini [Kompaniya nomi] (keyingi o‘rinlarda “biz”) taqdim etadi. Ushbu siyosat Lookly ilovasi va veb-saytida shaxsga doir ma’lumotlaringiz qanday yig‘ilishi, ishlatilishi va himoyalanishini tushuntiradi.',
        'Savol va so‘rovlar uchun: [aloqa email manzili].',
      ],
    },
    {
      heading: 'Qanday ma’lumotlarni yig‘amiz',
      paragraphs: [
        '• Hisob: email manzilingiz yoki telefon raqamingiz (ikkalasi ham bo‘lishi mumkin), ixtiyoriy ismingiz va parolingiz. Parol faqat qaytarib bo‘lmaydigan xesh ko‘rinishida saqlanadi. Faqat telefon raqami bilan ochilgan hisobda parol bo‘lmaydi.',
        '• SMS kodlar: telefon raqami bilan kirishda yoki raqamni profilga bog‘lashda 6 xonali kod yuboriladi. Kodning o‘zi saqlanmaydi, faqat uni tekshirish uchun shifrlangan izi saqlanadi. Kod 5 daqiqa amal qiladi va muddati tugagach bir kundan keyin o‘chiriladi. Xizmat jurnallariga kod ham, to‘liq raqam ham yozilmaydi.',
        '• Tug‘ilgan sana: ro‘yxatdan o‘tishda yoki profilda kiritsangiz saqlanadi; kiritish majburiy emas. U boshqa foydalanuvchilarga ko‘rsatilmaydi, AI xizmatlariga yuborilmaydi va xizmat jurnallariga yozilmaydi.',
        '• Profil va uslub: siz kiritgan uslub va rang afzalliklari, jins va bichim kabi ixtiyoriy profil ma’lumotlari.',
        '• Garderob: siz yuklagan kiyim rasmlari (asl nusxa va kichiklashtirilgan nusxalari), AI aniqlagan va siz tuzatgan belgilar: toifa, rang, mavsum va boshqalar.',
        '• Obrazlar: saqlagan obrazlaringiz, ularning nomlari va siz bergan baholar.',
        '• Obraz so‘rovlari: qachon va qaysi tadbir uchun obraz so‘raganingiz va nechta variant ko‘rsatilgani. Variantlarning o‘zi saqlanmaydi. Stilist tanlovi va izohi bir kun saqlanadi, keyin o‘chiriladi.',
        '• Stilist suhbatlari: stilistga yozgan xabarlaringiz va unga berilgan javoblar.',
        '• Rang profili: selfi asosida hisoblangan natija (fasl, ton va ranglar). Selfi faqat tahlil paytida serverda ishlanadi, hech qayerga yuborilmaydi va saqlanmaydi.',
        '• Joylashuv: ob-havo uchun ruxsat bersangiz, taxminiy joylashuvingiz (taxminan 1 km aniqlikkacha yaxlitlanadi) yoki siz tanlagan shahar. Joylashuv serverda hisobingizga bog‘lab saqlanmaydi; tanlagan shahringiz faqat qurilmangizda saqlanadi.',
        '• Faollik kunlari: ilovadan qaysi kunlari foydalanganingiz (har kunning birinchi kirish vaqti). Bu faqat umumiy statistika uchun ishlatiladi va 62 kundan keyin o‘chiriladi.',
        '• Texnik ma’lumotlar: kirish sessiyalari (qurilma nomi, ilova yoki brauzer turi). IP manzilingiz faqat suiiste’molni cheklash uchun vaqtincha ishlatiladi va saqlanmaydi. Xizmat jurnallariga xabarlaringiz, rasmlaringiz va email manzilingiz yozilmaydi.',
        '• Xatolar haqidagi hisobotlar: ilovada yoki veb-sahifada xato yuz bersa, uning texnik tavsifi (xato turi va matni, ilova versiyasi, qurilma va tizim turi, ochiq ekran) bizning serverimizga yuboriladi, xizmat jurnaliga yoziladi va xizmat sifatini kuzatish uchun 90 kun saqlanadi (xatoning dastur ichidagi izi saqlanmaydi). Hisobotdan email manzillari, tokenlar va havola parametrlari olib tashlanadi; u hisobingizga bog‘lanmaydi va uchinchi tomonga berilmaydi.',
      ],
    },
    {
      heading: 'Ma’lumotlardan nima uchun foydalanamiz',
      paragraphs: [
        '• Xizmatni ko‘rsatish: kiyimlaringizni tahlil qilish, obraz tavsiya qilish, stilist javoblari va ob-havoga moslash.',
        '• Yoshingiz: kiritilgan tug‘ilgan sana bo‘yicha 13 yoshga to‘lmaganlarni ro‘yxatdan o‘tkazmaymiz va bunday sanani profilda ham qabul qilmaymiz. Sanani kelgusida yoshingizga mos tavsiyalar berish uchun ham saqlaymiz. Undan boshqa hech narsa uchun foydalanilmaydi; yoshga mos tavsiyalar ishga tushirilsa, bu haqda shu siyosatda yozamiz.',
        '• Hisobingiz xavfsizligi: kirishni tekshirish, telefon raqamini SMS kod bilan tasdiqlash, sessiyalarni boshqarish, parolni tiklash va suiiste’molni cheklash.',
        '• Xizmat sifati: xatolar haqidagi hisobotlar va AI so‘rovlarining texnik ko‘rsatkichlari (tezlik, xato turi, sarf). Bu ko‘rsatkichlarda shaxsiy kontent bo‘lmaydi.',
        'Ma’lumotlaringizni sotmaymiz va reklama uchun ishlatmaymiz.',
      ],
    },
    {
      heading: 'AI va boshqa xizmat ko‘rsatuvchilar',
      paragraphs: [
        'Ayrim funksiyalar uchun ma’lumotlar O‘zbekistondan tashqaridagi xizmat ko‘rsatuvchilarga yuboriladi:',
        '• OpenAI — kiyim rasmlarini tahlil qilish. Rasm yuborishdan oldin qayta kodlanadi, undan EXIF va GPS kabi metama’lumotlar olib tashlanadi; fayl nomi yuborilmaydi.',
        '• OpenAI — stilist javoblari va obraz izohlari. Unga xabaringiz, kiyimlaringizning katalog belgilari (masalan, “qora, jinsi shim, kuz”), uslub va rang afzalliklaringiz, rang profilingiz xulosasi, ob-havo va tadbir yuboriladi.',
        '• Open-Meteo — ob-havo. Unga faqat yaxlitlangan koordinatalar yuboriladi.',
        'Bu xizmatlarga ismingiz, email manzilingiz, telefon raqamingiz, tug‘ilgan sanangiz va ichki identifikatorlar yuborilmaydi. Stilistga yozgan matningiz esa o‘zgarishsiz yuboriladi: unga boshqa odamlarning shaxsiy ma’lumotlarini yozmang.',
        'Pullik API shartlariga ko‘ra OpenAI bu ma’lumotlarni o‘z modellarini o‘qitish uchun ishlatmaydi. U suiiste’molni aniqlash uchun ma’lumotlarni 30 kungacha saqlaydi.',
        'Parolni tiklash xatlari pochta xizmati orqali yuboriladi: [pochta xizmati nomi va joylashuvi]. Unga faqat email manzilingiz va bir martalik havola beriladi.',
        'Kirish kodlari sms.onlinegroup.uz SMS shlyuzi orqali mobil aloqa tarmog‘ida yuboriladi. Unga faqat telefon raqamingiz va kod matni beriladi.',
      ],
    },
    {
      heading: 'Saqlash muddati',
      paragraphs: [
        'Ma’lumotlaringiz hisobingiz mavjud bo‘lguncha saqlanadi. Kiyim, obraz va rang profilini istalgan vaqtda alohida o‘chirishingiz mumkin. Stilist suhbatlarini hozircha alohida o‘chirib bo‘lmaydi: ular hisob bilan birga o‘chiriladi.',
        'Hisobni o‘chirsangiz, barcha ma’lumotlaringiz va rasmlaringiz darhol o‘chiriladi. Zaxira nusxalardan ular [zaxira nusxalar saqlanish muddati] ichida o‘chib ketadi.',
        'Bitta istisno: administratorlar hisobingiz bilan qilgan amallar (hisob kartasini ochish, hisobni cheklash, cheklovni olish yoki o‘chirish) xavfsizlik uchun administratorlar amallari jurnaliga email manzilingiz yoki telefon raqamingiz bilan yoziladi. Bu yozuvlar hisob o‘chirilgandan keyin ham 2 yil saqlanadi, so‘ng o‘chiriladi.',
        'Parolni tiklash havolasi 60 daqiqa amal qiladi va ishlatilgach o‘chiriladi. Xizmat jurnallari, jumladan xatolar haqidagi hisobotlar, [jurnallar saqlanish muddati] saqlanadi; xatolar haqidagi hisobotlarning statistika uchun saqlangan nusxasi 90 kundan keyin o‘chiriladi.',
      ],
    },
    {
      heading: 'Huquqlaringiz',
      paragraphs: [
        'Profil, garderob va obrazlaringizni ilovaning o‘zida ko‘rishingiz va tahrirlashingiz mumkin.',
        'Hisobingizni ilovada o‘chirishingiz mumkin: Profil → Hisobni o‘chirish.',
        'Tug‘ilgan sanani ilovada ko‘rishingiz, o‘zgartirishingiz yoki o‘chirishingiz mumkin: Profil → Profilni tahrirlash.',
        'Telefon raqamini profilga bog‘lashingiz yoki boshqasiga almashtirishingiz mumkin. Raqamni butunlay olib tashlash uchun [aloqa email manzili] ga yozing.',
        'Boshqa so‘rovlar, masalan ma’lumotlaringiz nusxasi uchun [aloqa email manzili] ga yozing.',
      ],
    },
    {
      heading: 'Voyaga yetmaganlar',
      paragraphs: [
        'Lookly 13 yoshga to‘lmagan bolalar uchun mo‘ljallanmagan va biz ulardan ataylab ma’lumot yig‘maymiz. Kiritilgan tug‘ilgan sana foydalanuvchi 13 yoshga to‘lmaganini ko‘rsatsa, uni ro‘yxatdan o‘tkazmaymiz.',
        '13 yoshdan 18 yoshgacha bo‘lgan foydalanuvchi Lookly’dan faqat ota-onasi yoki vasiysi (qonuniy vakili) roziligi bilan foydalanishi mumkin. Ro‘yxatdan o‘tishdagi rozilik belgisi shu rozilikni ham tasdiqlaydi.',
        'Tug‘ilgan sanani hujjat bilan tekshirmaymiz va shaxsni tasdiqlovchi hujjat so‘ramaymiz.',
        'Voyaga yetmagan foydalanuvchining ma’lumotlari boshqa foydalanuvchilarniki kabi himoyalanadi: sotilmaydi va reklama uchun ishlatilmaydi.',
        'Ota-ona yoki vasiy farzandining ma’lumotlari nusxasini olish yoki hisobini o‘chirishni so‘rash uchun [aloqa email manzili] ga yozishi mumkin. Foydalanuvchi 13 yoshga to‘lmagan bo‘lsa yoki 18 yoshga to‘lmasdan ota-ona yoxud vasiy roziligisiz ro‘yxatdan o‘tgan bo‘lsa va biz buni bilsak, hisobni cheklashimiz yoki o‘chirishimiz mumkin.',
      ],
    },
    {
      heading: 'Xavfsizlik',
      paragraphs: [
        'Ma’lumotlar HTTPS orqali shifrlangan holda uzatiladi. Rasmlaringiz faqat sizga qisqa muddatli imzolangan havolalar orqali ko‘rsatiladi. Parollar xeshlanadi.',
        'Parolni tiklash havolasi bir martalik. Yangi parol o‘rnatilgach, barcha qurilmalardagi kirishlar yakunlanadi.',
      ],
    },
    {
      heading: 'Ma’lumotlar qayerda saqlanadi',
      paragraphs: ['Ma’lumotlaringiz [hosting provayderi] serverlarida saqlanadi. Serverlar joylashuvi: [server joylashuvi].'],
    },
    {
      heading: 'O‘zgarishlar',
      paragraphs: [
        'Siyosat o‘zgarsa, yangi versiyasi va sanasini shu yerda e’lon qilamiz. Muhim o‘zgarishlar haqida ilova orqali xabar beramiz va kerak bo‘lsa qayta rozilik so‘raymiz.',
      ],
    },
  ],
}

const TERMS: LegalDocument = {
  id: 'terms',
  title: 'Foydalanish shartlari',
  sections: [
    {
      heading: 'Xizmat haqida',
      paragraphs: [
        'Lookly — garderobingizdagi kiyimlar asosida obraz tavsiya qiluvchi va AI stilist bilan suhbatlashish imkonini beruvchi ilova. Tavsiyalar maslahat xarakterida.',
      ],
    },
    {
      heading: 'Kim foydalanishi mumkin',
      paragraphs: [
        'Lookly’dan 13 yoshga to‘lgan shaxslar foydalanishi mumkin; 13 yoshga to‘lmaganlar undan foydalana olmaydi. 13 yoshdan 18 yoshgacha bo‘lgan shaxs Lookly’dan faqat ota-onasi yoki vasiysi (qonuniy vakili) roziligi bilan foydalanishi mumkin.',
        'Ro‘yxatdan o‘tishda rozilik belgisini qo‘yib, siz ushbu shartlar va Maxfiylik siyosatiga rozi ekaningizni, 18 yoshga to‘lmagan bo‘lsangiz esa ota-onangiz yoki vasiyingiz ham rozi ekanini tasdiqlaysiz.',
        'Ota-ona yoki vasiy farzandining hisobini o‘chirishni istalgan vaqtda so‘rashi mumkin (Maxfiylik siyosatiga qarang).',
        'Ro‘yxatdan o‘tishda to‘g‘ri email yoki o‘zingizga tegishli telefon raqamini kiriting, tug‘ilgan sanani kiritsangiz, to‘g‘risini kiriting va parolingizni hech kimga bermang. Hisobingizdagi harakatlar uchun o‘zingiz javobgarsiz.',
      ],
    },
    {
      heading: 'Siz yuklaydigan kontent',
      paragraphs: [
        'Faqat o‘zingizga tegishli yoki yuklashga huquqingiz bor rasmlarni yuklang. Boshqa odamlarning shaxsiy ma’lumotlarini, noqonuniy yoki haqoratli kontentni yuklamang.',
        'Rasmlaringiz sizniki bo‘lib qoladi. Biz ularni faqat xizmatni ko‘rsatish uchun ishlatamiz (Maxfiylik siyosatiga qarang).',
      ],
    },
    {
      heading: 'AI cheklovlari',
      paragraphs: [
        'AI tahlili va tavsiyalari xato bo‘lishi mumkin: kiyim belgilarini tekshiring va kerak bo‘lsa tuzating.',
        'Rang profili — taxminiy styling tavsiyasi, tibbiy yoki ilmiy xulosa emas.',
        'AI funksiyalarida kunlik foydalanish limitlari bor.',
      ],
    },
    {
      heading: 'Taqiqlangan harakatlar',
      paragraphs: [
        'Xizmatni buzishga, boshqa foydalanuvchilarning ma’lumotlariga kirishga, ommaviy avtomatlashtirilgan so‘rovlar yuborishga yoki xizmatni qonunga zid maqsadda ishlatishga urinmang.',
      ],
    },
    {
      heading: 'Hisobni o‘chirish va cheklash',
      paragraphs: [
        'Hisobingizni istalgan vaqtda ilovada o‘chirishingiz mumkin. Ushbu shartlar buzilsa, hisobni cheklashimiz yoki o‘chirishimiz mumkin.',
      ],
    },
    {
      heading: 'Javobgarlik',
      paragraphs: ['Xizmat “boricha” taqdim etiladi. [Javobgarlik chegaralari yurist tomonidan aniqlanadi.]'],
    },
    {
      heading: 'O‘zgarishlar va qo‘llaniladigan qonun',
      paragraphs: [
        'Shartlar o‘zgarsa, yangi versiyasi va sanasini e’lon qilamiz. Ushbu shartlarga O‘zbekiston Respublikasi qonunchiligi qo‘llaniladi.',
      ],
    },
    {
      heading: 'Aloqa',
      paragraphs: ['[aloqa email manzili]'],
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
