import Foundation
import Network

/// Telefonun Mac'e neden bağlanamadığı. Metinleri telefon uygulaması yazar.
enum ConnectionProblem: Equatable, Sendable {
    /// Mac ağda ama telefonun bağlandığı kapıyı açan yok: Kokpit kapalı ya da telefondan erişim çalışmıyor.
    case kokpitClosed
    /// Mac, Tailscale ağında çevrimiçi değil.
    case macOffline
    /// Telefondan Mac'in adresine giden yol yok; çoğunlukla telefondaki Tailscale kapalıdır.
    case noRoute
    /// Süre doldu ya da bağlantı kurulurken kesildi.
    case noAnswer
    /// Uygulamanın içindeki Tailscale bağlantıyı taşımıyor.
    case tailnetDown
    /// Mac'in eşleştirme anahtarı telefondakinden farklı.
    case keyMismatch
    /// Kurulu bağlantı koptu.
    case dropped

    /// `ending` yoksa süre dolmuştur. `embedded`: bağlantı uygulamanın içindeki Tailscale'in vekilinden geçiyor;
    /// `macIsOnline`: o Tailscale'e göre Mac çevrimiçi.
    init(_ ending: RemoteSocket.Ending?, embedded: Bool, macIsOnline: Bool) {
        switch ending {
        case .dropped:
            self = .dropped
        case .keyMismatch:
            self = .keyMismatch
        case .failed(.posix(.EINVAL)) where embedded:
            // Vekil "bu adrese bağlanamadım" dedi. Sistem, vekilin verdiği nedeni ayırmadan hep EINVAL bildirir.
            self = macIsOnline ? .kokpitClosed : .macOffline
        // Vekil varken bu iki hata Mac'ten değil, vekilin kendisinden gelir.
        case .failed(.posix(.ECONNREFUSED)):
            self = embedded ? .tailnetDown : .kokpitClosed
        case .failed(.posix(.ENETDOWN)):
            self = embedded ? .tailnetDown : .noRoute
        case .failed(.posix(.ENETUNREACH)), .failed(.posix(.EHOSTUNREACH)), .failed(.posix(.EHOSTDOWN)), .failed(.posix(.EADDRNOTAVAIL)):
            self = embedded && !macIsOnline ? .macOffline : .noRoute
        case .failed, nil:
            self = embedded && !macIsOnline ? .macOffline : .noAnswer
        }
    }
}
