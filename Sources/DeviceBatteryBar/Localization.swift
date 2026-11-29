import Foundation

enum L10n {
    static var language: String {
        let saved = UserDefaults.standard.string(forKey: "appLanguage") ?? "system"
        if saved == "system" {
            let preferred = Locale.preferredLanguages.first ?? "en"
            return preferred.lowercased().hasPrefix("ru") ? "ru" : "en"
        }
        return saved
    }

    static func text(_ key: String) -> String {
        let values: [String: [String: String]] = [
            "ru": [
                "header": "Заряд устройств",
                "settings": "Настройки",
                "noDevices": "Нет доступных показаний заряда",
                "refreshRate": "Частота обновления",
                "refreshNow": "Обновить сейчас",
                "quit": "Выйти",
                "seconds15": "15 секунд",
                "minute1": "1 минута",
                "minutes5": "5 минут",
                "language": "Язык",
                "systemLanguage": "Как в системе",
                "russian": "Русский",
                "english": "English",
                "launchAtLogin": "Запускать при входе в систему",
                "close": "Готово",
                "settingsDescription": "Настройки приложения",
                "accessibility": "Заряд подключённых устройств"
            ],
            "en": [
                "header": "Device Battery",
                "settings": "Settings",
                "noDevices": "No battery readings available",
                "refreshRate": "Refresh interval",
                "refreshNow": "Refresh now",
                "quit": "Quit",
                "seconds15": "15 seconds",
                "minute1": "1 minute",
                "minutes5": "5 minutes",
                "language": "Language",
                "systemLanguage": "System default",
                "russian": "Русский",
                "english": "English",
                "launchAtLogin": "Launch at login",
                "close": "Done",
                "settingsDescription": "Application settings",
                "accessibility": "Connected device battery levels"
            ]
        ]
        return values[language]?[key] ?? values["en"]?[key] ?? key
    }
}
