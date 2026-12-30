import Foundation
import SwiftUI

@MainActor
final class LanguageStore: ObservableObject {
    enum Language: String, CaseIterable, Identifiable {
        case ru = "RU"
        case en = "EN"
        var id: String { rawValue }
    }

    @Published var language: Language {
        didSet { UserDefaults.standard.set(language.rawValue, forKey: "batteryLife.language") }
    }

    init() {
        if let saved = UserDefaults.standard.string(forKey: "batteryLife.language"),
           let value = Language(rawValue: saved) {
            language = value
        } else {
            let preferred = Locale.preferredLanguages.first?.lowercased() ?? "en"
            language = preferred.hasPrefix("ru") ? .ru : .en
        }
    }

    func toggle() { language = language == .ru ? .en : .ru }
}

enum L10n {
    static func text(_ key: String, language: LanguageStore.Language) -> String {
        let ru: [String: String] = [
            "device": "Устройство", "battery": "Батарея", "loading": "Загрузка",
            "deviceModel": "Модель устройства", "system": "Система", "memory": "Память",
            "storage": "Накопитель", "uptime": "Время работы", "thermal": "Термосостояние",
            "powerSaving": "Энергосбережение", "normal": "Норма", "elevated": "Повышенное",
            "heating": "Нагрев", "critical": "Критическое", "on": "Включено", "off": "Выключено",
            "charge": "Заряд", "charging": "Заряжается", "notCharging": "Не подключено",
            "upload": "Загрузить файл аналитики", "instructions": "Как получить файл",
            "step1": "Настройки", "step2": "Конфиденциальность и безопасность",
            "step3": "Аналитика и улучшения", "step4": "Данные аналитики",
            "step5": "Найдите свежий Analytics-...ips.ca.synced и выберите Поделиться",
            "health": "Здоровье батареи", "design": "Заводская ёмкость", "nominal": "Текущая ёмкость",
            "cycles": "Циклы", "temperature": "Температура", "voltage": "Напряжение",
            "current": "Средний ток", "history": "История проверок", "clear": "Очистить",
            "noHistory": "Проверок пока нет", "official": "Официальный показатель",
            "real": "Реальный показатель", "tooLarge": "Файл слишком большой", "parseError": "Не удалось разобрать файл",
            "integrity": "Проверка целостности не пройдена", "free": "свободно", "used": "занято",
            "days": "д", "hours": "ч", "minutes": "мин", "unknown": "Нет данных"
        ]
        let en: [String: String] = [
            "device": "Device", "battery": "Battery", "loading": "Loading",
            "deviceModel": "Device model", "system": "System", "memory": "Memory",
            "storage": "Storage", "uptime": "Uptime", "thermal": "Thermal state",
            "powerSaving": "Low Power Mode", "normal": "Normal", "elevated": "Elevated",
            "heating": "Heating", "critical": "Critical", "on": "On", "off": "Off",
            "charge": "Charge", "charging": "Charging", "notCharging": "Not connected",
            "upload": "Upload analytics file", "instructions": "How to get the file",
            "step1": "Settings", "step2": "Privacy & Security", "step3": "Analytics & Improvements",
            "step4": "Analytics Data", "step5": "Find a recent Analytics-...ips.ca.synced and choose Share",
            "health": "Battery health", "design": "Design capacity", "nominal": "Current capacity",
            "cycles": "Cycles", "temperature": "Temperature", "voltage": "Voltage",
            "current": "Average current", "history": "Check history", "clear": "Clear",
            "noHistory": "No checks yet", "official": "Official value", "real": "Calculated value",
            "tooLarge": "File is too large", "parseError": "Could not parse the file",
            "integrity": "Integrity check failed", "free": "free", "used": "used",
            "days": "d", "hours": "h", "minutes": "min", "unknown": "No data"
        ]
        return (language == .ru ? ru : en)[key] ?? key
    }
}
