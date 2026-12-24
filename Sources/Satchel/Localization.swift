// Satchel · Localization.swift
// Two tiny helpers around the standard Apple localization table (Localizable.strings).
// The lookup key is always the English source text, so English stays the development language.

import Foundation

/// Returns the localized text for an English source string.
/// Falls back to the key itself when no translation exists (for example in tests or English macOS).
func L(_ key: String) -> String {
    NSLocalizedString(key, tableName: nil, bundle: .main, value: key, comment: "")
}

/// Returns a localized format string with the given arguments.
/// The key is the English format string, e.g. LF("Reading %@…", name).
func LF(_ key: String, _ arguments: CVarArg...) -> String {
    let format = NSLocalizedString(key, tableName: nil, bundle: .main, value: key, comment: "")
    return String(format: format, locale: Locale.current, arguments: arguments)
}
