// Satchel · Theme.swift

import SwiftUI
import AppKit
import Foundation
import AVFoundation
import Speech
import PDFKit
import Vision
import ImageIO
import UserNotifications
import EventKit
import Contacts
import ApplicationServices
import CryptoKit
import Network
import UniformTypeIdentifiers

struct ThemePalette {
    let background: Color
    let sidebar: Color
    let surface: Color
    let accent: Color
    let secondaryAccent: Color
    let text: Color
    let muted: Color
    let border: Color
    let userBubble: Color
    let assistantBubble: Color
    let buttonText: Color
    let link: Color
    let selection: Color
    let loader: Color
    let isDark: Bool
}

struct ColourSetting: Identifiable {
    let key: String
    let label: String
    var id: String { key }
}

struct KokoroVoiceOption: Identifiable {
    let id: String
    let name: String
}

enum ThemePreset: String, CaseIterable, Identifiable {
    case satchel = "Satchel"
    case satchelLight = "Satchel Light"
    case nebula = "Nebula"
    case midnight = "Midnight"
    case clarity = "Clarity"
    case emerald = "Emerald"
    case orchid = "Orchid"
    case amber = "Amber"
    case paper = "Paper"
    var id: String { rawValue }
    /// Name shown to people. The stored value of the dark theme stays "Satchel" so existing settings keep working.
    var title: String { self == .satchel ? "Satchel Dark" : rawValue }
    var subtitle: String {
        switch self {
        case .satchel: return "Warm leather brown, burnt orange and cream"
        case .satchelLight: return "Soft cream, deep orange and warm brown ink"
        case .nebula: return "Deep navy, luminous teal and soft champagne"
        case .midnight: return "Charcoal, violet and cool silver"
        case .clarity: return "Clean white, balanced blue and slate"
        case .emerald: return "Deep green, mint and soft ivory"
        case .orchid: return "Dark plum, orchid and pale rose"
        case .amber: return "Graphite, amber and warm neutral"
        case .paper: return "Warm paper, ink and muted blue"
        }
    }
    var palette: ThemePalette {
        switch self {
        case .satchel:
            return ThemePalette(background: Color(hex:"1E1713")!, sidebar: Color(hex:"17110D")!, surface: Color(hex:"2A201A")!, accent: Color(hex:"F28C38")!, secondaryAccent: Color(hex:"F3D9B1")!, text: Color(hex:"FAF3EA")!, muted: Color(hex:"BBAA99")!, border: Color(hex:"4A3A2E")!, userBubble: Color(hex:"4A3322")!, assistantBubble: Color(hex:"2A201A")!, buttonText: Color(hex:"20120A")!, link: Color(hex:"FFB26B")!, selection: Color(hex:"6B4425")!, loader: Color(hex:"F28C38")!, isDark:true)
        case .satchelLight:
            return ThemePalette(background: Color(hex:"F7F1E8")!, sidebar: Color(hex:"EFE5D6")!, surface: Color(hex:"FFFCF7")!, accent: Color(hex:"C75B12")!, secondaryAccent: Color(hex:"8A5A33")!, text: Color(hex:"2A1D14")!, muted: Color(hex:"6F5C4B")!, border: Color(hex:"E2D3BE")!, userBubble: Color(hex:"F6E2CB")!, assistantBubble: Color(hex:"FFFCF7")!, buttonText: Color(hex:"FFFFFF")!, link: Color(hex:"A84A0C")!, selection: Color(hex:"F4D5B0")!, loader: Color(hex:"C75B12")!, isDark:false)
        case .nebula:
            return ThemePalette(background: Color(hex:"101722")!, sidebar: Color(hex:"0C131D")!, surface: Color(hex:"182332")!, accent: Color(hex:"72D7D0")!, secondaryAccent: Color(hex:"E6B96A")!, text: Color(hex:"F3F6FA")!, muted: Color(hex:"A5B1C2")!, border: Color(hex:"344657")!, userBubble: Color(hex:"26384A")!, assistantBubble: Color(hex:"182332")!, buttonText: Color(hex:"071719")!, link: Color(hex:"8FE5DF")!, selection: Color(hex:"315C68")!, loader: Color(hex:"72D7D0")!, isDark:true)
        case .midnight:
            return ThemePalette(background: Color(hex:"171821")!, sidebar: Color(hex:"11121A")!, surface: Color(hex:"222431")!, accent: Color(hex:"A99BFF")!, secondaryAccent: Color(hex:"D6D2F0")!, text: Color(hex:"F3F1FA")!, muted: Color(hex:"AAA8B9")!, border: Color(hex:"414052")!, userBubble: Color(hex:"34324B")!, assistantBubble: Color(hex:"222431")!, buttonText: Color(hex:"171522")!, link: Color(hex:"C2B9FF")!, selection: Color(hex:"4A426F")!, loader: Color(hex:"A99BFF")!, isDark:true)
        case .clarity:
            return ThemePalette(background: Color(hex:"F3F6FC")!, sidebar: Color(hex:"E8EDF7")!, surface: Color(hex:"FFFFFF")!, accent: Color(hex:"4268C8")!, secondaryAccent: Color(hex:"7F96C9")!, text: Color(hex:"202A3B")!, muted: Color(hex:"68758B")!, border: Color(hex:"D6DEEC")!, userBubble: Color(hex:"E4EBFA")!, assistantBubble: Color(hex:"FFFFFF")!, buttonText: Color(hex:"FFFFFF")!, link: Color(hex:"315DBA")!, selection: Color(hex:"D6E2FF")!, loader: Color(hex:"4268C8")!, isDark:false)
        case .emerald:
            return ThemePalette(background: Color(hex:"14201D")!, sidebar: Color(hex:"101A17")!, surface: Color(hex:"1D2D28")!, accent: Color(hex:"70D0AA")!, secondaryAccent: Color(hex:"B7D8C7")!, text: Color(hex:"EFF7F1")!, muted: Color(hex:"A3B8AC")!, border: Color(hex:"385347")!, userBubble: Color(hex:"29483B")!, assistantBubble: Color(hex:"1D2D28")!, buttonText: Color(hex:"102019")!, link: Color(hex:"8DE4BD")!, selection: Color(hex:"315D49")!, loader: Color(hex:"70D0AA")!, isDark:true)
        case .orchid:
            return ThemePalette(background: Color(hex:"241B29")!, sidebar: Color(hex:"1B1420")!, surface: Color(hex:"302337")!, accent: Color(hex:"D99BCF")!, secondaryAccent: Color(hex:"B9A0C5")!, text: Color(hex:"F8F0F7")!, muted: Color(hex:"C0AFC0")!, border: Color(hex:"59445D")!, userBubble: Color(hex:"49334D")!, assistantBubble: Color(hex:"302337")!, buttonText: Color(hex:"281827")!, link: Color(hex:"EAB8E1")!, selection: Color(hex:"624568")!, loader: Color(hex:"D99BCF")!, isDark:true)
        case .amber:
            return ThemePalette(background: Color(hex:"202329")!, sidebar: Color(hex:"181B21")!, surface: Color(hex:"2A2F37")!, accent: Color(hex:"E8AA52")!, secondaryAccent: Color(hex:"D8C49F")!, text: Color(hex:"F5F2EB")!, muted: Color(hex:"B5B1A8")!, border: Color(hex:"51483B")!, userBubble: Color(hex:"463B2C")!, assistantBubble: Color(hex:"2A2F37")!, buttonText: Color(hex:"21180B")!, link: Color(hex:"F2C47D")!, selection: Color(hex:"5B482F")!, loader: Color(hex:"E8AA52")!, isDark:true)
        case .paper:
            return ThemePalette(background: Color(hex:"F1EFE9")!, sidebar: Color(hex:"E7E4DC")!, surface: Color(hex:"FAF9F5")!, accent: Color(hex:"526F91")!, secondaryAccent: Color(hex:"9A8769")!, text: Color(hex:"292D32")!, muted: Color(hex:"73777B")!, border: Color(hex:"D8D4CB")!, userBubble: Color(hex:"E4E9EF")!, assistantBubble: Color(hex:"FAF9F5")!, buttonText: Color(hex:"FFFFFF")!, link: Color(hex:"3F638B")!, selection: Color(hex:"D6E0EA")!, loader: Color(hex:"526F91")!, isDark:false)
        }
    }
}

enum Brand {
    static var background = ThemePreset.satchel.palette.background
    static var sidebar = ThemePreset.satchel.palette.sidebar
    static var surface = ThemePreset.satchel.palette.surface
    static var accent = ThemePreset.satchel.palette.accent
    static var secondaryAccent = ThemePreset.satchel.palette.secondaryAccent
    static var text = ThemePreset.satchel.palette.text
    static var muted = ThemePreset.satchel.palette.muted
    static var border = ThemePreset.satchel.palette.border
    static var userBubble = ThemePreset.satchel.palette.userBubble
    static var assistantBubble = ThemePreset.satchel.palette.assistantBubble
    static var buttonText = ThemePreset.satchel.palette.buttonText
    static var link = ThemePreset.satchel.palette.link
    static var selection = ThemePreset.satchel.palette.selection
    static var loader = ThemePreset.satchel.palette.loader
    static var isDark = true

    // Compatibility aliases used throughout the existing interface.
    static var ivory: Color { background }
    static var green: Color { accent }
    static var ink: Color { text }
    static var gold: Color { secondaryAccent }
    static var panel: Color { surface }

    static func apply(_ preset: ThemePreset, overrides: [String:String] = [:]) {
        let p = preset.palette
        background=p.background; sidebar=p.sidebar; surface=p.surface; accent=p.accent
        secondaryAccent=p.secondaryAccent; text=p.text; muted=p.muted; border=p.border
        userBubble=p.userBubble; assistantBubble=p.assistantBubble; buttonText=p.buttonText
        link=p.link; selection=p.selection; loader=p.loader; isDark=p.isDark
        for (key,value) in overrides { set(key, Color(hex:value)) }
    }
    static func set(_ key:String, _ colour:Color?) {
        guard let c=colour else { return }
        switch key {
        case "background": background=c
        case "sidebar": sidebar=c
        case "surface": surface=c
        case "accent": accent=c
        case "secondaryAccent": secondaryAccent=c
        case "text": text=c
        case "muted": muted=c
        case "border": border=c
        case "userBubble": userBubble=c
        case "assistantBubble": assistantBubble=c
        case "buttonText": buttonText=c
        case "link": link=c
        case "selection": selection=c
        case "loader": loader=c
        default: break
        }
    }
}

extension Color {
    init?(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        guard let value = UInt64(cleaned, radix: 16), cleaned.count == 6 else { return nil }
        self.init(.sRGB, red: Double((value >> 16) & 0xFF) / 255, green: Double((value >> 8) & 0xFF) / 255, blue: Double(value & 0xFF) / 255, opacity: 1)
    }
    var hexString: String {
        let colour = NSColor(self).usingColorSpace(.deviceRGB) ?? NSColor.black
        return String(format: "%02X%02X%02X", Int(colour.redComponent * 255), Int(colour.greenComponent * 255), Int(colour.blueComponent * 255))
    }
}
