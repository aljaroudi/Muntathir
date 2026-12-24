import XCTest

// Shared by the iOS (MarketingScreenshotTests) and Mac (MacMarketingScreenshotTests) store captures.

private func captureLocale(_ identifier: String) -> Locale {
    Locale(identifier: identifier.isEmpty ? "en-US" : identifier)
}

/// Calendar, Next month, Tools, no-translation option, Highlight, Fajr — in the capture language.
func marketingLabels(for identifier: String) throws -> [String] {
    let locale = captureLocale(identifier)
    let language = try XCTUnwrap(locale.language.languageCode?.identifier)
        + (locale.language.languageCode?.identifier == "zh" ? "-\(locale.language.script!.identifier)" : "")
    return try XCTUnwrap([
        "en": ["Calendar", "Next month", "Tools", "None", "Highlight", "Fajr"],
        "ar": ["التقويم", "الشهر التالي", "الأدوات", "بدون ترجمة", "تظليل", "الفجر"],
        "fa": ["تقویم", "ماه بعد", "ابزارها", "هیچ‌کدام", "برجسته‌سازی", "صبح"],
        "fr": ["Calendrier", "Mois suivant", "Outils", "Aucune", "Surligner", "Fajr"],
        "de": ["Kalender", "Nächster Monat", "Werkzeuge", "Keine", "Markieren", "Fajr"],
        "id": ["Kalender", "Bulan berikutnya", "Alat", "Tidak ada", "Sorot", "Subuh"],
        "it": ["Calendario", "Mese successivo", "Strumenti", "Nessuna", "Evidenzia", "Fajr"],
        "ja": ["カレンダー", "次の月", "ツール", "なし", "ハイライト", "ファジュル"],
        "ms": ["Kalendar", "Bulan seterusnya", "Alatan", "Tiada", "Serlahkan", "Subuh"],
        "ru": ["Календарь", "Следующий месяц", "Инструменты", "Нет", "Выделить", "Фаджр"],
        "es": ["Calendario", "Mes siguiente", "Herramientas", "Ninguna", "Resaltar", "Fajr"],
        "tr": ["Takvim", "Sonraki ay", "Araçlar", "Yok", "Vurgula", "Sabah"],
        "ur": ["تقویم", "اگلا مہینہ", "اوزار", "کوئی نہیں", "نمایاں کریں", "فجر"],
        "zh-Hans": ["日历", "下个月", "工具", "无", "高亮", "晨礼"],
        "zh-Hant": ["行事曆", "下個月", "工具", "無", "螢光標記", "晨禮"],
    ][language], "Unsupported capture language: \(identifier)")
}

/// The Quran translation picker row the capture selects for this language.
func marketingTranslationLabel(for identifier: String) throws -> String {
    let locale = captureLocale(identifier)
    let language = locale.language.languageCode?.identifier ?? "en"
    let translationLanguage = switch language {
    case "de", "ru", "es", "fa": language
    case "zh": locale.language.script?.identifier == "Hant" ? "zh-Hant" : "zh-Hans"
    default: "en"
    }
    return language == "ar" ? try marketingLabels(for: identifier)[3] : try XCTUnwrap(locale.localizedString(forIdentifier: translationLanguage))
}
