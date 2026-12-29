package weather

import "lookly/internal/i18n"

// City is a city whose weather can be asked for by name. ID, the names and
// the coordinates (public city centres) are the app's own
// (apps/mobile/lib/core/weather/data/cities.dart); a test compares them.
type City struct {
	ID       string
	Lat, Lon float64
	Name     i18n.Text
}

// Cities are the regional centres of Uzbekistan.
var Cities = []City{
	{"tashkent", 41.31, 69.28, i18n.T("Toshkent", "Tashkent", "Ташкент")},
	{"samarkand", 39.65, 66.96, i18n.T("Samarqand", "Samarkand", "Самарканд")},
	{"bukhara", 39.77, 64.42, i18n.T("Buxoro", "Bukhara", "Бухара")},
	{"andijan", 40.78, 72.34, i18n.T("Andijon", "Andijan", "Андижан")},
	{"namangan", 41.00, 71.67, i18n.T("Namangan", "Namangan", "Наманган")},
	{"fergana", 40.39, 71.78, i18n.T("Farg‘ona", "Fergana", "Фергана")},
	{"nukus", 42.46, 59.60, i18n.T("Nukus", "Nukus", "Нукус")},
	{"karshi", 38.86, 65.79, i18n.T("Qarshi", "Karshi", "Карши")},
	{"termez", 37.22, 67.28, i18n.T("Termiz", "Termez", "Термез")},
	{"jizzakh", 40.12, 67.84, i18n.T("Jizzax", "Jizzakh", "Джизак")},
	{"gulistan", 40.49, 68.78, i18n.T("Guliston", "Gulistan", "Гулистан")},
	{"navoi", 40.10, 65.38, i18n.T("Navoiy", "Navoi", "Навои")},
	{"urgench", 41.55, 60.63, i18n.T("Urganch", "Urgench", "Ургенч")},
}

// CityByID is the city named id.
func CityByID(id string) (City, bool) {
	for _, c := range Cities {
		if c.ID == id {
			return c, true
		}
	}
	return City{}, false
}
