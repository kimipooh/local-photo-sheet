import Foundation

/// 画面に出す文言の取り出し口。日本語の原文をキーにし、訳は Resources/*.lproj に置く。
/// 言語はmacOSがアプリごとに決める（対応言語がなければ英語）。
/// 訳した文字列は表示にだけ使い、処理の判定には使わない。
public enum L10n {
    struct Source {
        var bundle: Bundle
        /// 単数・複数の規則は、地域の設定ではなく表示中の言語に合わせる。
        var locale: Locale

        static let app = Source(
            bundle: .main,
            locale: Locale(identifier: Bundle.main.preferredLocalizations.first ?? "en"))
    }

    /// テストで言語を差し替えるとき以外は変えない。
    nonisolated(unsafe) static var source = Source.app

    public static func string(_ key: String.LocalizationValue) -> String {
        String(localized: key, bundle: source.bundle, locale: source.locale)
    }
}
