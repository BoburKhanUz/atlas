# Lookly: telefonda tekshirish ro‘yxati (egasi uchun)

<!-- The owner's short Uzbek version of mobile-device-test-plan.md (F1.3). Each step names
the plan's IDs; the owner reports results in chat and they are recorded in the plan. -->

Bu ro‘yxatni Android telefoningizda, staging ilova bilan bajarasiz. Har bir bandni
bajaring va natijasini menga chatda yozing, masalan: **"3 — ha"** yoki **"5 — yo‘q:
rasm yon tomonga burilib chiqdi"**. Natijalarni men tekshiruv rejasiga yozib boraman.

Natija uchun so‘zlar: **ha** (kutilgandek bo‘ldi), **yo‘q** (boshqacha bo‘ldi, nima
bo‘lganini yozing), **o‘tkazdim** (qila olmadim yoki kerak emas).

Xato bo‘lsa, iloji bo‘lsa ekranni rasmga oling (skrinshot) va chatga yuboring.

## Tayyorgarlik

- Ilova: GitHub → Actions → **Staging APK** → Run workflow. Taxminan 15 daqiqada ish
  sahifasida `lookly-staging-apk` fayli chiqadi. Uni telefonga yuklab, ichidagi APK ni
  o‘rnating.
- Server: lookly.uz dagi staging serveri oxirgi o‘zgarishlar bilan yangilangan bo‘lsin
  (Deploy ni o‘zingiz ishga tushirasiz).
- Yangi sinov hisobi oching. Shaxsiy hisobingizni ishlatmang.
- Rasmlar: 3–4 ta kiyim rasmi (bittasi oddiy fonda, bittasi aralash fonda), bitta
  xira (ataylab qimirlatib olingan) rasm va bitta tik (portret) olingan rasm.
- **Pul haqida:** staging serverda haqiqiy AI yoqilgan bo‘lsa, har bir rasm tahlili,
  stilist savoli va obraz izohi pullik. Kelishilgan chegara: butun sinov uchun
  ko‘pi bilan $5 (2026-12-19). Sinovdan oldin OpenAI hisobida shu chegarani qo‘ying.

## A. O‘zingiz bajarasiz (taxminan 50 daqiqa)

1. **O‘rnatish va belgi** (A01, A47). Ilovani o‘rnating va oching.
   Kutiladi: belgi binafsha fonda och rangli "L" va nomi "Lookly". Ochilishda
   ekran milt etmasdan logotip chiqadi, keyin kirish sahifasi ochiladi.
2. **Kirish va yangi hisob** (A35). Yangi raqam yoki email yozing → kelgan kodni kiriting →
   "Yana bir qadam" chiqadi. Tug‘ilgan sanani tanlamasdan va yagona belgini (shartlar,
   maxfiylik siyosati va 18+) qo‘ymasdan tugmani bosib ko‘ring.
   Kutiladi: ikkalasisiz davom etib bo‘lmaydi. Hujjat havolasini ochib orqaga
   qaytsangiz, yozganlaringiz o‘chmaydi.
3. **Kamera** (A04, A05). Garderob → Qo‘shish → Kamera.
   Kutiladi: birinchi marta avval sun’iy intellekt uchun ikki rozilik so‘raladi, ikkala
   belgini qo‘yib "Roziman"ni bosing. Kamera ruxsati shundan keyin so‘raladi. Rasm olinadi, yuklanadi va
   garderobda chiqadi. Boshqa safar ruxsatni rad eting: tushunarli xabar chiqadi,
   galereyadan qo‘shish baribir ishlaydi.
4. **Galereya** (A06, A07). Qo‘shish → Galereya → rasm tanlang.
   Kutiladi: rasm yuklanadi. Telefoningiz Android 13 yoki yangiroq bo‘lsa, xotiraga
   ruxsat so‘ralmaydi, tizimning rasm tanlash oynasi ochiladi.
5. **Fonni olib tashlash** (A46). Bir kiyimni oddiy fonda, birini aralash fonda
   kameradan qo‘shing.
   Kutiladi: "Rasm tayyorlanmoqda…" dan keyin kiyim och fonda, ostida yumshoq soya
   bilan chiqadi va "Fonni olib tashlash" yoqilgan bo‘ladi. O‘chirsangiz, asl rasm
   chiqadi. Qaysi birini yuklasangiz, garderobda o‘sha ko‘rinadi. Devor yoki pol
   rasmida asl rasm chiqadi, almashtirish tugmasi bo‘lmaydi.
6. **Yuklash tezligi** (A43, F1). Wi-Fi da va mobil internetda (4G) bittadan kiyim
   qo‘shing.
   Kutiladi: yuklash va tahlil cho‘zilib ketmaydi, oxirida kiyim yoki tushunarli
   xato chiqadi. Hech qachon cheksiz aylanib turmaydi. Taxminan necha soniya
   ketganini yozing.
7. **Tik rasm** (A09). Telefonni tik ushlab olingan rasmni qo‘shing.
   Kutiladi: garderobdagi kichik rasmda ham, kiyim sahifasida ham rasm to‘g‘ri
   (yonboshlab emas) turadi.
8. **Xira rasm** (A41). Xira rasmni qo‘shib ko‘ring.
   Kutiladi: "Rasm aniq emas…" degan xabar chiqadi, kiyim qo‘shilmaydi. Haqiqiy AI
   yoqilmagan bo‘lsa, bu bandni o‘tkazib yuboring.
9. **Ob-havo** (A15, A16, A17). Asosiy → yuqoridagi ob-havo
   tugmasi → "Ob-havoni ko‘rish".
   Kutiladi: joylashuv ruxsati faqat bosganingizdan keyin so‘raladi, taxminiy
   joylashuv yetadi. Rad etsangiz, shaharni qo‘lda tanlash taklif qilinadi.
10. **Obraz tuzish** (A42). Garderobda kamida 3 ta kiyim (ust, past, oyoq kiyim)
    bo‘lsin. Obrazlar → yangi obraz tuzing va saqlang.
    Kutiladi: obraz o‘zbekcha izoh bilan chiqadi va saqlanadi.
11. **Kalendar va "Kiydim"** (A52). Kalendar → bugungi kun → saqlangan obrazni
    tanlang → "Kiydim".
    Kutiladi: kunda obraz belgilanadi. Ilovani yopib ochganingizda ham turadi.
12. **Ertalabki eslatma** (A51). Profil (yuqori o‘ngdagi doira) →
    "Ertalabki eslatma" ni yoqing. Bildirishnoma
    ruxsatini bering va vaqtni 2–3 daqiqa keyinga qo‘ying. Ilovani yoping.
    Kutiladi: belgilangan vaqtda (Android bir necha daqiqa kechiktirishi mumkin)
    bugungi obraz haqida bildirishnoma keladi. Bosganingizda ilova ochiladi.
13. **Stilist** (A29, A54). Stilistga o‘zbekcha savol bering, masalan "Ertaga ishga
    nima kiyay?".
    Kutiladi: javob o‘zbekcha. U aytgan kiyimlar rasmlari bilan chiqadi. "Saqlash"
    ishlaydi. "Boshqa variant", "Rasmiyroq" va "Issiqroq" tugmalari yangi javob
    beradi. Yozayotganda klaviatura matnni yopib qo‘ymaydi.
14. **Garderob statistikasi** (A53). Profil → "Garderob statistikasi".
    Kutiladi: kiyimlar soni, ranglar va 0–100 lik balans bahosi maslahatlar bilan
    chiqadi. Raqamlar garderobingizga mos.
15. **Rang profili o‘chiq** (A34). Profil → rang profili.
    Kutiladi: “Bu bo‘lim vaqtincha ishlamayapti.” yozuvi chiqadi, selfi so‘ralmaydi.
    Yuqoridagi savatcha avvalgi rang profilini o‘chiradi.
16. **Katta shrift** (A30). Telefon sozlamalarida shrift o‘lchamini eng kattasiga
    qo‘ying va asosiy sahifalarni ko‘rib chiqing.
    Kutiladi: hamma joy o‘qiladi, tugmalar kesilib qolmaydi, chatga yozish mumkin.
17. **Internetsiz** (A24). Parvoz rejimini yoqing va ilovada yuring, keyin o‘chiring.
    Kutiladi: internet yo‘qligi haqida xabar chiqadi, ochilgan sahifalar turadi.
    Internet qaytganda hammasi davom etadi, hech narsa ikki marta saqlanmaydi.
18. **Qayta ochish** (A21, A23). Ilovani butunlay yoping (so‘nggi ilovalar
    ro‘yxatidan surib tashlang) va qayta oching.
    Kutiladi: tizimdan chiqmagansiz, "Asosiy" sahifasi ochiladi.
19. **Ko‘p kiyim bilan** (A28, F1). Garderobda 20 tadan ortiq kiyim bo‘lgach,
    ro‘yxatni tez yuqoriga-pastga suring.
    Kutiladi: silliq suriladi, qotmaydi, rasmlar yo‘qolib qolmaydi.
20. **Bir yo‘la bir nechta rasm** (A56). Garderob → Qo‘shish → Galereyadan tanlash →
    4–5 ta rasmni birdan belgilang. Keyin 12 ta rasm belgilab ko‘ring.
    Kutiladi: rasmlar birin-ketin yuboriladi ("Rasm 3 / 5 yuborilmoqda…"), oxirida
    "5 tadan 5 tasi qo‘shildi" chiqadi; har biri garderobda tahlil qilinayotgan
    kartochka bo‘lib chiqadi. 12 ta tanlansa, 10 tasi qo‘shiladi va "Yana 2 ta rasm
    tanlangan edi…" deb aytiladi.
21. **Obrazni ulashish** (A55). Rasmli kiyimlardan iborat obrazni oching → yuqori
    o‘ngdagi "Ulashish" tugmasi.
    Kutiladi: telefonning ulashish oynasi ochiladi; Telegram'ga yuborsangiz, obraz
    rasmi (nomi, kiyimlar, Lookly belgisi) va "Bugungi obrazim: …" matni boradi.
    Oynani hech narsa tanlamay yopsangiz, xato chiqmaydi.
22. **Hisobni o‘chirish** (A33). Eng oxirida: Profil → hisobni o‘chirish → tasdiqlash
    so‘zini yozing.
    Kutiladi: "Hisobingiz o‘chirildi." chiqadi. O‘sha raqam yoki email bilan kirsangiz,
    yangi, bo‘sh hisob ochiladi.

## B. Men bilan birga (server yoki admin panel kerak)

Bularni boshlashdan oldin menga yozing: serverda nima o‘zgartirilishini birga
kelishamiz.

23. **Kirish usullari** (A37–A39). Pochta yuborish sozlangan bo‘lsa: Profil → "Kirish
    usullari" → emailni ulang yoki o‘zgartiring → xatdagi kod.
    Kutiladi: email shu sahifada ko‘rinadi; chiqib, shu emailga kelgan kod bilan
    o‘sha hisobga kirasiz.
24. **Majburiy yangilash** (A48). Admin panel → Tizim sozlamalari → Mobil ilova:
    minimal versiyani ko‘taring → ilovada "Yangi versiya chiqdi" chiqadi. Keyin
    minimal versiyani qaytaring.
25. **Ixtiyoriy yangilash** (A49). Chiqarilgan versiyani ko‘taring → "Yangi versiya
    tayyor" oynasi chiqadi. "Keyinroq" ni bosgach, u qayta chiqmaydi.
26. **Texnik tanaffus** (A50). "Texnik tanaffus" ni yoqing → ilovada xabar va
    tugash vaqti (Toshkent vaqtida) chiqadi. O‘chirgach, ilova odatdagidek ishlaydi.
27. **Telefon raqam bilan kirish** (M8). Haqiqiy SMS pullik, shuning uchun alohida
    roziligingiz bilan qilinadi.
28. **Telegram orqali kirish** (A57–A59). Bot ulangan va "Telegram orqali kirish" yoqilgan
    bo‘lsa: ilovada shu tugma → botda "Boshlash" → "Raqamni ulashish" → kelgan kodni
    ilovaga yozing.
    Kutiladi: yangi raqamda "Yana bir qadam" chiqadi. Hisobi bor raqamda bir marta SMS kod
    so‘raladi (SMS pullik, roziligingiz bilan). Telegramda turganda ilovani yopib
    tashlasangiz ham, qayta ochganda kod yoziladigan sahifa chiqadi.
29. **Profilda Telegram** (A60–A61). Bot ulangan va bildirishnomalar yoqilgan bo‘lsa:
    Profil → "Telegram" → "Telegramni ulash" → botda "Boshlash" → kelgan kodni ilovaga
    yozing. Keyin "Ertalabki obraz" ni yoqib, vaqtini tanlang.
    Kutiladi: "Telegram ulandi." chiqadi, tanlangan vaqtda bot bitta obraz yuboradi.
    "Uzish" dan keyin bot uzilgani haqida bitta oxirgi xabar yuboradi, boshqa yozmaydi.

Kompyuter va maxsus dasturlar kerak bo‘lgan bandlarni (A02, A03, A10–A14, A22, A25–A27,
A31, A32, A40, A44, A45) men yoki dasturchi alohida bajaradi, sizdan talab qilinmaydi.

## C. Keyinroq: iPhone

iPhone tekshiruvlari (I01–I19) TestFlight orqali qilinadi. Buning uchun avval Apple
dasturchi hisobi kerak. Hisob tayyor bo‘lgach, iPhone uchun alohida ro‘yxat beraman.
