import CommonCrypto
import CryptoKit
import Foundation
import SQLite3
import Testing
import WebKit
@testable import Kokpit

/// Bütün çerezler uydurmadır; Chrome'un, Safari'nin dosyaları ve Anahtar Zinciri okunmaz.
@Suite("Çerez içe aktarma")
struct CookieImportTests {
    private let key = ChromeCookies.key(from: Data("deneme-parola".utf8))

    private func folder() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: "kokpit-cerez-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func encrypted(_ value: String, host: String, prefixed: Bool) throws -> String {
        let plain = (prefixed ? Data(SHA256.hash(data: Data(host.utf8))) : Data()) + Data(value.utf8)
        let data = Data("v10".utf8) + (try #require(ChromeCookies.crypt(plain, key: key, operation: kCCEncrypt)))
        return "X'" + data.map { String(format: "%02x", $0) }.joined() + "'"
    }

    private func database(in folder: URL) throws -> URL {
        let file = folder.appending(path: "Cookies")
        let future = Int64((Date().timeIntervalSince1970 + 86_400 + 11_644_473_600) * 1_000_000)
        var sql = """
        CREATE TABLE cookies(creation_utc INTEGER, host_key TEXT, top_frame_site_key TEXT, name TEXT, value TEXT, encrypted_value BLOB, path TEXT,
          expires_utc INTEGER, is_secure INTEGER, is_httponly INTEGER, samesite INTEGER);
        CREATE TABLE meta(key TEXT, value TEXT);
        INSERT INTO meta VALUES('version', '24');
        """
        func add(_ host: String, _ top: String, _ name: String, _ blob: String, _ expires: Int64) {
            sql += "INSERT INTO cookies VALUES(1,'\(host)','\(top)','\(name)','',\(blob),'/',\(expires),1,1,1);"
        }
        add(".github.com", "", "yeni", try encrypted("değer-1", host: ".github.com", prefixed: true), future)
        add("gist.github.com", "", "eski", try encrypted("deger-2", host: "gist.github.com", prefixed: false), 0)
        add(".github.com", "", "bitmis", try encrypted("x", host: ".github.com", prefixed: true), 13_000_000_000_000_000)
        add(".github.com", "https://baska.com", "gomulu", try encrypted("x", host: ".github.com", prefixed: true), future)
        add(".banka.com.tr", "", "oturum", try encrypted("gizli", host: ".banka.com.tr", prefixed: true), future)
        var handle: OpaquePointer?
        defer { sqlite3_close(handle) }
        try #require(sqlite3_open(file.path(percentEncoded: false), &handle) == SQLITE_OK)
        try #require(sqlite3_exec(handle, sql, nil, nil, nil) == SQLITE_OK)
        return file
    }

    @Test func chromedanYalnizcaSecilenSitelerinGecerliCerezleriGelir() throws {
        let folder = try folder(), file = try database(in: folder)
        let sites = try ChromeCookies.sites(in: file, temporary: folder)
        // Süresi dolan ve başka siteye gömülü çerez sayılmaz. Boyut ad + şifreli uzunluktan tahmin: "yeni" + "değer-1"
        // (8 bayt) tam çıkar; özetsiz eski biçimdeki "eski" için değer 0 sayılır.
        #expect(sites == [CookieSite(name: "banka.com.tr", count: 1, bytes: 6 + 8), CookieSite(name: "github.com", count: 2, bytes: 4 + 8 + 4)])

        let cookies = try ChromeCookies.cookies(of: ["github.com"], in: file, key: key, temporary: folder)
        #expect(cookies.map(\.name) == ["yeni", "eski"])
        #expect(cookies.map(\.value) == ["değer-1", "deger-2"])
        #expect(cookies[0].expires != nil && cookies[1].expires == nil)
        #expect(cookies.allSatisfy { $0.isSecure && $0.isHTTPOnly && $0.sameSite == .sameSiteLax })
        // Okumak için alınan kopya geride kalmaz.
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false)) == ["Cookies"])
        // Yanlış anahtarla bozuk değer aktarılmaz.
        let wrong = ChromeCookies.key(from: Data("yanlis".utf8))
        #expect(try ChromeCookies.cookies(of: ["banka.com.tr"], in: file, key: wrong, temporary: folder).allSatisfy { $0.value != "gizli" })
    }

    @Test func chromeProfilleriAdlariylaBulunur() throws {
        let root = try folder()
        for name in ["Default/Network", "Profile 1", "Profile 2", "System Profile"] {
            try FileManager.default.createDirectory(at: root.appending(path: name), withIntermediateDirectories: true)
        }
        for name in ["Default/Network/Cookies", "Profile 1/Cookies"] { try Data().write(to: root.appending(path: name)) }
        try Data(#"{"profile":{"info_cache":{"Default":{"name":"İş"}}}}"#.utf8).write(to: root.appending(path: "Local State"))
        #expect(try ChromeCookies.profiles(root: root).map(\.name) == ["İş", "Profile 1"])
    }

    /// macOS 27 başka uygulamanın klasörünü sormadan kapatır; "Chrome bulunamadı" denirse kullanıcı ne yapacağını bilemez.
    @Test func okunamayanChromeKlasoruBulunamadiSayilmaz() throws {
        let root = try folder(), path = root.path(percentEncoded: false)
        #expect(throws: CookieImportError.notFound("Chrome")) { try ChromeCookies.profiles(root: root.appending(path: "yok")) }
        #expect(try ChromeCookies.profiles(root: root).isEmpty)
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: path) }
        #expect(throws: CookieImportError.needsChromeAccess) { try ChromeCookies.profiles(root: root) }
    }

    @Test func varsayilanAdliChromeProfilindeHesaptakiAdGorunur() {
        // Chrome varsayılan adı ("Kişi 1") yerine kendisi de Google hesabındaki adı gösterir.
        let signedIn: [String: Any] = ["name": "Kişi 1", "is_using_default_name": true, "gaia_name": "Ada Deneme", "user_name": "ada@ornek.com"]
        #expect(ChromeCookies.displayName(folder: "Default", info: signedIn) == "Ada Deneme · ada@ornek.com")
        // Kullanıcının verdiği ad korunur.
        let custom: [String: Any] = ["name": "İş", "is_using_default_name": false, "gaia_name": "Ada Deneme", "user_name": "ada@ornek.com"]
        #expect(ChromeCookies.displayName(folder: "Profile 1", info: custom) == "İş · ada@ornek.com")
        // Girişsiz profilde Chrome'un adı, hiç bilgi yoksa klasör adı.
        #expect(ChromeCookies.displayName(folder: "Profile 2", info: ["name": "Kişi 2", "is_using_default_name": true, "gaia_name": ""]) == "Kişi 2")
        #expect(ChromeCookies.displayName(folder: "Profile 3", info: nil) == "Profile 3")
    }

    @Test func safariCerezBoyutuAdVeDegerinBaytlaridir() {
        let cookies = [ImportedCookie(host: ".ornek.com", name: "oturum", value: "değer"), ImportedCookie(host: "www.ornek.com", name: "a", value: "bc")]
        #expect(cookies[0].size == 6 + 6)
        #expect(CookieSite.group(cookies.map { ($0.host, $0.size) }) == [CookieSite(name: "ornek.com", count: 2, bytes: 12 + 3)])
    }

    @Test func siteAdlariGruplanir() {
        #expect(CookieSite.name(of: ".gist.github.com") == "github.com")
        #expect(CookieSite.name(of: "www.ornek.com.tr") == "ornek.com.tr")
        #expect(CookieSite.name(of: "a.b.co.uk") == "b.co.uk")
        #expect(CookieSite.name(of: "localhost") == "localhost")
        #expect(CookieSite.name(of: "192.168.1.5") == "192.168.1.5")
    }

    private func safariFile(expires: Double) -> Data {
        func little(_ value: Int) -> Data { withUnsafeBytes(of: UInt32(value).littleEndian) { Data($0) } }
        func big(_ value: Int) -> Data { withUnsafeBytes(of: UInt32(value).bigEndian) { Data($0) } }
        func double(_ value: Double) -> Data { withUnsafeBytes(of: value.bitPattern.littleEndian) { Data($0) } }
        let texts = [".ornek.com", "oturum", "/", "abc"].map { Data($0.utf8) + [0] }
        var offsets: [Int] = [], next = 56
        for text in texts { offsets.append(next); next += text.count }
        var cookie = little(next) + little(0) + little(5) + little(0)
        for offset in offsets { cookie += little(offset) }
        cookie += little(0) + little(0) + double(expires) + double(0)
        texts.forEach { cookie += $0 }
        let page = big(0x100) + little(1) + little(16) + little(0) + cookie
        return Data("cook".utf8) + big(1) + big(page.count) + page
    }

    @Test func safariDosyasiCozulurVeBozukDosyaCokertmez() throws {
        let data = safariFile(expires: Date().addingTimeInterval(3600).timeIntervalSinceReferenceDate)
        let cookie = try #require(SafariCookies.parse(data)?.first)
        #expect(cookie.host == ".ornek.com" && cookie.name == "oturum" && cookie.path == "/" && cookie.value == "abc")
        #expect(cookie.isSecure && cookie.isHTTPOnly && cookie.expires != nil)
        for length in 0..<data.count { _ = SafariCookies.parse(data.prefix(length)) }
        for index in data.indices {
            var broken = data
            broken[index] = 0xFF
            _ = SafariCookies.parse(broken)
        }
        let file = try folder().appending(path: "c")
        try safariFile(expires: 1).write(to: file)
        #expect(try SafariCookies.read(file).isEmpty)
        #expect(throws: CookieImportError.notFound("Safari")) { try SafariCookies.read(file.appending(path: "yok")) }
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: file.path(percentEncoded: false))
        #expect(throws: CookieImportError.needsFullDiskAccess) { try SafariCookies.read(file) }
    }

    @MainActor @Test func cerezlerHesabaYazilirVeYalnizcaAktarilanlarSilinir() async throws {
        let store = WKWebsiteDataStore.nonPersistent(), account = Account(name: "Deneme")
        let name = "kokpit-cerez-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let own = try #require(ImportedCookie(host: "kendi.com", name: "k", value: "1", expires: .now + 3600).httpCookie)
        await store.httpCookieStore.setCookie(own)

        let cookies = [ImportedCookie(host: ".github.com", name: "a", value: "gizli", isSecure: true, isHTTPOnly: true, expires: .now + 3600, sameSite: .sameSiteLax),
                       ImportedCookie(host: "gist.github.com", name: "b", value: "2")]
        #expect(await CookieStore.add(cookies, for: account, in: store, defaults: defaults) == 2)
        let written = await store.httpCookieStore.allCookies()
        let first = try #require(written.first { $0.name == "a" })
        #expect(first.domain == ".github.com" && first.value == "gizli" && first.isSecure && first.isHTTPOnly && first.sameSitePolicy == .sameSiteLax)
        #expect(written.first { $0.name == "b" }?.domain == "gist.github.com")
        #expect(CookieStore.importedSites(for: account, defaults: defaults) == ["github.com"])

        let local = try #require(ImportedCookie(host: ".github.com", name: "local", value: "koru").httpCookie)
        await store.httpCookieStore.setCookie(local)
        let other = Account(name: "İkinci")
        let separate = WKWebsiteDataStore.nonPersistent()
        let sibling = ImportedCookie(host: ".github.com", name: "a", value: "ikinci")
        #expect(await CookieStore.add([sibling], for: other, in: separate, defaults: defaults) == 1)
        await CookieStore.removeImported(for: account, in: store, defaults: defaults)
        #expect(await separate.httpCookieStore.allCookies().map(\.value) == ["ikinci"])
        #expect(CookieStore.importedSites(for: other, defaults: defaults) == ["github.com"])
        #expect(await store.httpCookieStore.allCookies().map(\.name).sorted() == ["k", "local"])
        #expect(CookieStore.importedSites(for: account, defaults: defaults).isEmpty)
        defaults.set(["github.com"], forKey: "importedCookieSites.\(account.id.uuidString)")
        #expect(CookieStore.legacySites(for: account, defaults: defaults) == ["github.com"])
        await CookieStore.removeImported(for: account, in: store, defaults: defaults)
        #expect(await store.httpCookieStore.allCookies().map(\.name) == ["k"])
        #expect(CookieStore.legacySites(for: account, defaults: defaults).isEmpty)
    }
}
