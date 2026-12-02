/// Dates in Uzbek as the app shows them (Latin script, month in lower case).
library;

const _weekdays = ['Dushanba', 'Seshanba', 'Chorshanba', 'Payshanba', 'Juma', 'Shanba', 'Yakshanba'];
const _months = [
  'yanvar',
  'fevral',
  'mart',
  'aprel',
  'may',
  'iyun',
  'iyul',
  'avgust',
  'sentabr',
  'oktabr',
  'noyabr',
  'dekabr',
];

/// "2-dekabr" (the phone's local date of [d]).
String uzbekDayMonth(DateTime d) => '${d.day}-${_months[d.month - 1]}';

/// "Dushanba, 19-oktabr".
String uzbekDate(DateTime d) => '${_weekdays[d.weekday - 1]}, ${uzbekDayMonth(d)}';
