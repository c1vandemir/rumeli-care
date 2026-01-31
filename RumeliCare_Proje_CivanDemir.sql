-- ==========================================================
-- 0. TEMİZLİK VE KURULUM
-- ==========================================================
-- Eski veritabanı varsa sil (Hata almamak için)
DROP DATABASE IF EXISTS RumeliCare;

-- Yeni veritabanını oluştur
CREATE DATABASE RumeliCare;
USE RumeliCare;

-- ==========================================================
-- 1. BAĞIMSIZ TABLOLAR (Önce bunlar kurulmalı)
-- ==========================================================

-- Bölümler: Hastanenin fiziksel ve idari birimleri
CREATE TABLE Bolumler (
    BolumID INT PRIMARY KEY AUTO_INCREMENT,
    BolumAdi VARCHAR(50) NOT NULL,
    Kat INT,
    CalismaSaatleri VARCHAR(50) -- Örn: '09:00-17:00'
);

-- İlaçlar: Reçetelerde kullanılacak ilaç kataloğu
CREATE TABLE Ilaclar (
    IlacID INT PRIMARY KEY AUTO_INCREMENT,
    IlacAdi VARCHAR(100) NOT NULL,
    EtkenMadde VARCHAR(100), -- Alerji kontrolü için kritik alan
    Fiyat DECIMAL(10,2)      -- Para birimleri için her zaman DECIMAL kullanılır
);

-- Hastalar: Hizmet alan kişiler
CREATE TABLE Hastalar (
    HastaID INT PRIMARY KEY AUTO_INCREMENT,
    TCNo CHAR(11) UNIQUE NOT NULL, -- TC ile arama yapılacağı için UNIQUE
    AdSoyad VARCHAR(100) NOT NULL,
    DogumTarihi DATE,
    Cinsiyet ENUM('E', 'K'),       -- Sadece iki seçenek olduğu için ENUM (Performans sağlar)
    Telefon VARCHAR(15),
    Adres TEXT,
    KanGrubu VARCHAR(5),
    Alerjiler TEXT,                -- 'Penisilin, Aspirin' gibi metin tutulacak
    KayitTarihi DATETIME DEFAULT CURRENT_TIMESTAMP,
    SonZiyaretTarihi DATETIME
);

-- İşlem Logları: Sistemdeki hareketleri izlemek için (Güvenlik)
CREATE TABLE IslemLoglari (
    LogID INT PRIMARY KEY AUTO_INCREMENT,
    IslemTarihi DATETIME DEFAULT CURRENT_TIMESTAMP,
    IslemTipi VARCHAR(50), -- Örn: 'İPTAL', 'SİLME'
    Aciklama TEXT,
    Kullanici VARCHAR(50)  -- İşlemi yapan kişi
);

-- ==========================================================
-- 2. BAĞIMLI TABLOLAR (İlişkilerin başladığı yer)
-- ==========================================================

-- Doktorlar: Bölümlere bağlıdır
CREATE TABLE Doktorlar (
    DoktorID INT PRIMARY KEY AUTO_INCREMENT,
    SicilNo VARCHAR(10) UNIQUE NOT NULL,
    AdSoyad VARCHAR(100) NOT NULL,
    UzmanlikAlani VARCHAR(50),
    Iletisim VARCHAR(15),
    MuayeneUcreti DECIMAL(10,2) NOT NULL,
    BolumID INT,
    -- Foreign Key: Bir doktor silinirse geçmiş veriler bozulmasın diye kısıtlama koyuyoruz
    FOREIGN KEY (BolumID) REFERENCES Bolumler(BolumID)
);

-- Randevular: Hasta ve Doktor arasındaki köprüdür
CREATE TABLE Randevular (
    RandevuID INT PRIMARY KEY AUTO_INCREMENT,
    HastaID INT,
    DoktorID INT,
    RandevuTarihi DATE NOT NULL,
    RandevuSaati TIME NOT NULL,
    Durum ENUM('Bekliyor', 'Tamamlandı', 'İptal') DEFAULT 'Bekliyor',
    OlusturmaTarihi DATETIME DEFAULT CURRENT_TIMESTAMP,
    IptalTarihi DATETIME,
    -- İlişkiler
    FOREIGN KEY (HastaID) REFERENCES Hastalar(HastaID),
    FOREIGN KEY (DoktorID) REFERENCES Doktorlar(DoktorID)
);

-- Muayeneler: Sadece tamamlanan randevular için oluşur (1-e-1 İlişki)
CREATE TABLE Muayeneler (
    MuayeneID INT PRIMARY KEY AUTO_INCREMENT,
    RandevuID INT UNIQUE, -- Bir randevunun sadece BİR muayene kaydı olabilir
    Sikayet TEXT,
    Teshis TEXT,
    TedaviNotu TEXT,
    KontrolGerekli TINYINT(1) DEFAULT 0, -- 0: Hayır, 1: Evet
    MuayeneTarihi DATETIME DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (RandevuID) REFERENCES Randevular(RandevuID)
);

-- Reçeteler: Muayeneye bağlıdır
CREATE TABLE Receteler (
    ReceteID INT PRIMARY KEY AUTO_INCREMENT,
    MuayeneID INT,
    Tarih DATETIME DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (MuayeneID) REFERENCES Muayeneler(MuayeneID)
);

-- Reçete Detay: Çoka-Çok ilişkiyi çözen tablo (Bir reçetede çok ilaç olabilir)
CREATE TABLE ReceteDetay (
    DetayID INT PRIMARY KEY AUTO_INCREMENT,
    ReceteID INT,
    IlacID INT,
    Dozaj VARCHAR(50),      -- Örn: 'Günde 2x1 tok karna'
    Talimat VARCHAR(255),
    FOREIGN KEY (ReceteID) REFERENCES Receteler(ReceteID),
    FOREIGN KEY (IlacID) REFERENCES Ilaclar(IlacID)
);

-- Faturalar: Muayeneye bağlıdır
CREATE TABLE Faturalar (
    FaturaID INT PRIMARY KEY AUTO_INCREMENT,
    MuayeneID INT,
    ToplamTutar DECIMAL(10,2),
    OdemeDurumu ENUM('Ödendi', 'Bekliyor') DEFAULT 'Bekliyor',
    OdemeYontemi ENUM('Nakit', 'Kredi Kartı', 'Havale'),
    FaturaTarihi DATETIME DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (MuayeneID) REFERENCES Muayeneler(MuayeneID)
);

-- Performans için İndeksler (Sorguları hızlandırır)
CREATE INDEX idx_HastaTC ON Hastalar(TCNo);
CREATE INDEX idx_RandevuTarih ON Randevular(RandevuTarihi);

USE RumeliCare;

-- ==========================================================
-- 2. TRIGGERLAR (Otomatik Tetikleyiciler) [cite: 64]
-- ==========================================================
DELIMITER //

-- T1: Randevu Çakışma Kontrolü [cite: 66]
-- Amaç: Aynı doktora aynı saatte ikinci randevuyu engellemek.
CREATE TRIGGER trg_RandevuCakismaKontrol
BEFORE INSERT ON Randevular
FOR EACH ROW
BEGIN
    IF EXISTS (SELECT 1 FROM Randevular 
               WHERE DoktorID = NEW.DoktorID 
               AND RandevuTarihi = NEW.RandevuTarihi 
               AND RandevuSaati = NEW.RandevuSaati 
               AND Durum != 'İptal') THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'HATA: Doktorun bu saatte başka randevusu var!';
    END IF;
END //

-- T2: Otomatik Fatura Oluşturma [cite: 67]
-- Amaç: Muayene biter bitmez ücreti yansıtmak.
CREATE TRIGGER trg_OtomatikFatura
AFTER INSERT ON Muayeneler
FOR EACH ROW
BEGIN
    DECLARE v_Ucret DECIMAL(10,2);
    -- Doktorun ücretini bul
    SELECT D.MuayeneUcreti INTO v_Ucret 
    FROM Doktorlar D 
    JOIN Randevular R ON D.DoktorID = R.DoktorID 
    WHERE R.RandevuID = NEW.RandevuID;

    -- Faturayı oluştur
    INSERT INTO Faturalar (MuayeneID, ToplamTutar, OdemeDurumu)
    VALUES (NEW.MuayeneID, v_Ucret, 'Bekliyor');
END //

-- T3: Randevu İptal Loglama [cite: 68]
-- Amaç: İptal edilen randevuları güvenlik için kayıt altına almak.
CREATE TRIGGER trg_RandevuIptalLog
AFTER UPDATE ON Randevular
FOR EACH ROW
BEGIN
    IF OLD.Durum != 'İptal' AND NEW.Durum = 'İptal' THEN
        INSERT INTO IslemLoglari (IslemTipi, Aciklama, Kullanici)
        VALUES ('İPTAL', CONCAT('Randevu ID ', NEW.RandevuID, ' iptal edildi.'), 'Sistem');
    END IF;
END //

-- T4: Son Ziyaret Güncelleme [cite: 69]
-- Amaç: Hastanın en son ne zaman geldiğini otomatik güncellemek.
CREATE TRIGGER trg_HastaSonZiyaret
AFTER INSERT ON Muayeneler
FOR EACH ROW
BEGIN
    UPDATE Hastalar H
    JOIN Randevular R ON H.HastaID = R.HastaID
    SET H.SonZiyaretTarihi = NOW()
    WHERE R.RandevuID = NEW.RandevuID;
END //

-- ==========================================================
-- 3. STORED PROCEDURES (İş Mantığı) [cite: 53]
-- ==========================================================

-- P1: Yeni Randevu Oluşturma [cite: 55]
CREATE PROCEDURE sp_RandevuOlustur(IN p_HastaID INT, IN p_DoktorID INT, IN p_Tarih DATE, IN p_Saat TIME)
BEGIN
    INSERT INTO Randevular (HastaID, DoktorID, RandevuTarihi, RandevuSaati)
    VALUES (p_HastaID, p_DoktorID, p_Tarih, p_Saat);
    -- Başarılı olursa ID döner
    SELECT LAST_INSERT_ID() AS YeniRandevuID;
END //

-- P2: Muayene Tamamlama [cite: 57, 58]
CREATE PROCEDURE sp_MuayeneTamamla(IN p_RandevuID INT, IN p_Sikayet TEXT, IN p_Teshis TEXT, IN p_TedaviNotu TEXT)
BEGIN
    -- 1. Randevu durumunu güncelle
    UPDATE Randevular SET Durum = 'Tamamlandı' WHERE RandevuID = p_RandevuID;
    -- 2. Muayene kaydını gir (Bu işlem T2 Trigger'ını tetikler ve fatura oluşur)
    INSERT INTO Muayeneler (RandevuID, Sikayet, Teshis, TedaviNotu)
    VALUES (p_RandevuID, p_Sikayet, p_Teshis, p_TedaviNotu);
END //

-- P3: Alerji Kontrollü Reçete Yazma (PROJENİN YILDIZI) [cite: 59, 60]
CREATE PROCEDURE sp_ReceteOlustur(IN p_MuayeneID INT, IN p_IlacID INT, IN p_Dozaj VARCHAR(50), IN p_Talimat VARCHAR(255))
BEGIN
    DECLARE v_AlerjiVarMi INT DEFAULT 0;
    
    -- Alerji Kontrolü: Hastanın alerjileri içinde ilacın etken maddesi geçiyor mu?
    SELECT COUNT(*) INTO v_AlerjiVarMi 
    FROM Hastalar H
    JOIN Randevular R ON H.HastaID = R.HastaID
    JOIN Muayeneler M ON R.RandevuID = M.RandevuID
    JOIN Ilaclar I ON I.IlacID = p_IlacID
    WHERE M.MuayeneID = p_MuayeneID 
    AND H.Alerjiler LIKE CONCAT('%', I.EtkenMadde, '%'); -- Örn: '%Penisilin%'

    IF v_AlerjiVarMi > 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'HATA: Hastanın bu ilaca ALERJİSİ var! Reçete yazılamaz.';
    ELSE
        -- Reçete yoksa oluştur
        IF NOT EXISTS (SELECT 1 FROM Receteler WHERE MuayeneID = p_MuayeneID) THEN
            INSERT INTO Receteler (MuayeneID) VALUES (p_MuayeneID);
        END IF;
        
        -- İlacı ekle
        INSERT INTO ReceteDetay (ReceteID, IlacID, Dozaj, Talimat)
        SELECT ReceteID, p_IlacID, p_Dozaj, p_Talimat 
        FROM Receteler WHERE MuayeneID = p_MuayeneID;
    END IF;
END //

-- P4: Hasta Geçmişi (Eksikti, eklendi) [cite: 61]
CREATE PROCEDURE sp_HastaGecmisi(IN p_HastaID INT)
BEGIN
    SELECT R.RandevuTarihi, D.AdSoyad AS Doktor, M.Teshis, M.TedaviNotu
    FROM Randevular R
    LEFT JOIN Muayeneler M ON R.RandevuID = M.RandevuID
    JOIN Doktorlar D ON R.DoktorID = D.DoktorID
    WHERE R.HastaID = p_HastaID
    ORDER BY R.RandevuTarihi DESC;
END //

-- P5: Günlük Rapor [cite: 62]
CREATE PROCEDURE sp_GunlukRapor(IN p_Tarih DATE)
BEGIN
    SELECT 
        COUNT(*) AS ToplamRandevu,
        SUM(CASE WHEN Durum = 'Tamamlandı' THEN 1 ELSE 0 END) AS Tamamlanan,
        SUM(CASE WHEN Durum = 'İptal' THEN 1 ELSE 0 END) AS Iptal,
        (SELECT IFNULL(SUM(ToplamTutar),0) FROM Faturalar F 
         JOIN Muayeneler M ON F.MuayeneID = M.MuayeneID 
         JOIN Randevular R ON M.RandevuID = R.RandevuID 
         WHERE R.RandevuTarihi = p_Tarih) AS Ciro
    FROM Randevular WHERE RandevuTarihi = p_Tarih;
END //

-- P6: Doktor Randevuları (Eksikti, eklendi) [cite: 63]
CREATE PROCEDURE sp_DoktorRandevulari(IN p_DoktorID INT, IN p_Baslangic DATE, IN p_Bitis DATE)
BEGIN
    SELECT R.RandevuTarihi, R.RandevuSaati, H.AdSoyad, R.Durum
    FROM Randevular R
    JOIN Hastalar H ON R.HastaID = H.HastaID
    WHERE R.DoktorID = p_DoktorID AND R.RandevuTarihi BETWEEN p_Baslangic AND p_Bitis;
END //

DELIMITER ;

USE RumeliCare;

-- ==========================================================
-- 4. TEST VERİLERİ (Sistemi Doldurma)
-- ==========================================================

-- 1. BÖLÜMLER (6 Adet)
INSERT INTO Bolumler (BolumAdi, Kat, CalismaSaatleri) VALUES 
('Dahiliye', 1, '09:00-17:00'),
('Kardiyoloji', 2, '09:00-17:00'),
('Ortopedi', 1, '09:00-17:00'),
('Dermatoloji', 3, '09:00-16:00'),
('Göz Hastalıkları', 3, '09:00-17:00'),
('Kulak Burun Boğaz', 2, '09:00-17:00');

-- 2. DOKTORLAR (10 Adet)
INSERT INTO Doktorlar (SicilNo, AdSoyad, UzmanlikAlani, Iletisim, MuayeneUcreti, BolumID) VALUES 
('DR001', 'Dr. Mehmet Demir', 'Kardiyolog', '555-1001', 1500.00, 2), -- Kardiyoloji
('DR002', 'Dr. Ayşe Yılmaz', 'Dahiliye Uzmanı', '555-1002', 1200.00, 1),
('DR003', 'Dr. Zeynep Kara', 'Göz Doktoru', '555-1003', 1300.00, 5), -- Göz
('DR004', 'Dr. Ali Veli', 'Ortopedist', '555-1004', 1400.00, 3),
('DR005', 'Dr. Fatma Şahin', 'Dermatolog', '555-1005', 1250.00, 4),
('DR006', 'Dr. Ahmet Koç', 'KBB Uzmanı', '555-1006', 1100.00, 6),
('DR007', 'Dr. Elif Çelik', 'Dahiliye Uzmanı', '555-1007', 1200.00, 1),
('DR008', 'Dr. Burak Can', 'Kardiyolog', '555-1008', 1500.00, 2),
('DR009', 'Dr. Seda Nur', 'Göz Doktoru', '555-1009', 1300.00, 5),
('DR010', 'Dr. Kerem Aslan', 'Ortopedist', '555-1010', 1400.00, 3);

-- 3. İLAÇLAR (Alerji testi için kritik veriler)
INSERT INTO Ilaclar (IlacAdi, EtkenMadde, Fiyat) VALUES 
('Augmentin 1000mg', 'Amoksisilin', 350.00), -- Penisilin grubu!
('Parol 500mg', 'Parasetamol', 50.00),
('Majezik', 'Flurbiprofen', 120.00),
('Apranax', 'Naproksen', 140.00),
('Beloc 50mg', 'Metoprolol', 180.00), -- Kalp ilacı
('Coraspin 100mg', 'Asetilsalisilik Asit', 45.00), -- Kan sulandırıcı
('Tylolhot', 'Parasetamol', 150.00),
('Aspirin', 'Asetilsalisilik Asit', 40.00),
('Fucidin Krem', 'Fusidik Asit', 200.00),
('Lansor', 'Lansoprazol', 250.00);

-- 4. HASTALAR (20 Adet + Özel Senaryo Hastaları) 
INSERT INTO Hastalar (TCNo, AdSoyad, DogumTarihi, Cinsiyet, Alerjiler) VALUES 
('12345678901', 'Ayşe Yılmaz', '1980-05-15', 'K', NULL), -- Normal Hasta [cite: 84]
('22345678902', 'Ali Kaya', '1990-10-20', 'E', 'Amoksisilin, Penisilin'), -- ALERJİK HASTA! 
('32345678903', 'Veli Demir', '1975-01-01', 'E', NULL),
('42345678904', 'Fatma Çelik', '1985-03-30', 'K', 'Parasetamol'),
('52345678905', 'Mehmet Öz', '1995-07-12', 'E', NULL),
('62345678906', 'Zeynep Su', '2000-11-11', 'K', NULL),
('72345678907', 'Ahmet Taş', '1960-08-25', 'E', 'Aspirin'),
('82345678908', 'Selin Ak', '1992-04-14', 'K', NULL),
('92345678909', 'Can Yücel', '1988-09-09', 'E', NULL),
('10345678910', 'Ece Dağ', '1999-12-30', 'K', 'Polen'),
('11345678911', 'Mert Kan', '1982-02-18', 'E', NULL),
('12345678912', 'Seda Sayan', '1970-06-06', 'K', NULL),
('13345678913', 'Cem Yılmaz', '1973-04-23', 'E', NULL),
('14345678914', 'Okan Bayülgen', '1964-03-23', 'E', 'Toz'),
('15345678915', 'Hadise Açıkgöz', '1985-10-22', 'K', NULL),
('16345678916', 'Tarkan Tevetoğlu', '1972-10-17', 'E', NULL),
('17345678917', 'Sezen Aksu', '1954-07-13', 'K', NULL),
('18345678918', 'Barış Manço', '1943-01-02', 'E', NULL),
('19345678919', 'Müslüm Gürses', '1953-05-07', 'E', 'Alkol'),
('20345678920', 'Neşet Ertaş', '1938-02-01', 'E', NULL);

-- 5. RANDEVULAR (Geçmiş ve Gelecek Randevular - 25 Adet Örnek) 
-- (Hepsini tek tek yazmak yerine kritik olanları ve toplu olanları ekliyoruz)
INSERT INTO Randevular (HastaID, DoktorID, RandevuTarihi, RandevuSaati, Durum) VALUES 
(1, 1, CURDATE(), '10:00:00', 'Bekliyor'), -- Bugünün randevusu (Ayşe Yılmaz) [cite: 85]
(2, 2, CURDATE(), '11:00:00', 'Bekliyor'), -- Bugünün randevusu (Ali Kaya)
(3, 3, CURDATE(), '14:00:00', 'Bekliyor'), -- Bugünün randevusu
(4, 1, '2025-12-01', '09:00:00', 'Tamamlandı'), -- Geçmiş
(5, 2, '2025-12-01', '10:00:00', 'Tamamlandı'),
(1, 1, '2025-12-02', '11:00:00', 'Tamamlandı'),
(2, 5, '2025-12-05', '13:00:00', 'Tamamlandı'),
(6, 4, '2025-12-10', '10:30:00', 'Tamamlandı'),
(7, 6, '2025-12-11', '14:20:00', 'İptal'), -- İptal örneği [cite: 24]
(8, 2, '2025-12-12', '09:15:00', 'Tamamlandı'),
(9, 3, '2025-12-15', '16:00:00', 'Bekliyor'), -- Gelecek/Bekleyen
(10, 1, '2026-02-01', '10:00:00', 'Bekliyor'), -- İleri tarih
(2, 1, '2025-11-20', '11:00:00', 'Tamamlandı'),
(3, 4, '2025-11-21', '12:00:00', 'Tamamlandı'),
(4, 5, '2025-11-22', '14:00:00', 'Tamamlandı'),
(5, 6, '2025-11-23', '09:00:00', 'Tamamlandı'),
(11, 2, CURDATE(), '15:30:00', 'Bekliyor'), -- Bugün
(12, 2, CURDATE() + INTERVAL 1 DAY, '10:00:00', 'Bekliyor'); -- Yarın

-- 6. MUAYENELER (DÜZELTİLMİŞ HALİ)
INSERT INTO Muayeneler (RandevuID, Sikayet, Teshis, TedaviNotu) VALUES 
(4, 'Göğüs ağrısı ve çarpıntı', 'Hipertansiyon', 'İlaç tedavisi başlandı.'), -- Senaryo 2'ye uygun düzeltildi 
(5, 'Mide yanması', 'Gastrit', 'Diyet önerildi.'),
(6, 'Kontrol', 'İyileşme var', 'Aynen devam.'),
(7, 'Sivilce sorunu', 'Akne Vulgaris', 'Krem yazıldı.'),
(8, 'Diz ağrısı', 'Menisküs Yırtığı', 'MR istendi.'),
(10, 'Boğaz ağrısı', 'Farenjit', 'Antibiyotik verildi.'),
(13, 'Çarpıntı', 'Taşikardi', 'EKG çekildi.'),
(14, 'Bel ağrısı', 'Bel Fıtığı', 'Fizik tedavi.'),
(15, 'Kaşıntı', 'Egzama', 'Losyon verildi.'),
(16, 'Kulak çınlaması', 'Tinnitus', 'Takip edilecek.');
-- NOT: Trigger (T2) sayesinde bu muayeneler girildiği an FATURALAR otomatik oluştu! [cite: 67]

-- 7. REÇETELER VE DETAYLARI 
-- (Muayene ID'lerine göre reçete yazıyoruz)

-- Reçete 1 (MuayeneID: 1 - Hipertansiyon hastası)
INSERT INTO Receteler (MuayeneID) VALUES (1);
INSERT INTO ReceteDetay (ReceteID, IlacID, Dozaj, Talimat) VALUES 
(1, 5, '1x1', 'Sabahları tok karna'), -- Beloc [cite: 88]
(1, 6, '1x1', 'Akşamları tok karna'); -- Coraspin [cite: 88]

-- Reçete 2 (MuayeneID: 2 - Gastrit hastası)
INSERT INTO Receteler (MuayeneID) VALUES (2);
INSERT INTO ReceteDetay (ReceteID, IlacID, Dozaj, Talimat) VALUES 
(2, 10, '1x1', 'Sabah aç karna'); -- Lansor

-- Reçete 3 (MuayeneID: 4 - Akne hastası)
INSERT INTO Receteler (MuayeneID) VALUES (4);
INSERT INTO ReceteDetay (ReceteID, IlacID, Dozaj, Talimat) VALUES 
(3, 9, '2x1', 'Sorunlu bölgeye sürünüz'); -- Fucidin

USE RumeliCare;

-- ==========================================================
-- 5. VIEWLAR (Raporlama Ekranları)
-- ==========================================================

-- V1: Bugünün Randevuları
-- Sekreterin sabah gelince açıp bakacağı ekran.
CREATE VIEW vw_BugununRandevulari AS
SELECT 
    R.RandevuSaati, 
    H.AdSoyad AS Hasta, 
    D.AdSoyad AS Doktor, 
    B.BolumAdi, 
    R.Durum
FROM Randevular R
JOIN Hastalar H ON R.HastaID = H.HastaID
JOIN Doktorlar D ON R.DoktorID = D.DoktorID
JOIN Bolumler B ON D.BolumID = B.BolumID
WHERE R.RandevuTarihi = CURDATE();

-- V2: Ödenmemiş Faturalar
-- Muhasebenin takip edeceği ekran.
CREATE VIEW vw_OdenmemiFaturalar AS
SELECT 
    H.AdSoyad, 
    F.ToplamTutar, 
    M.MuayeneTarihi
FROM Faturalar F
JOIN Muayeneler M ON F.MuayeneID = M.MuayeneID
JOIN Randevular R ON M.RandevuID = R.RandevuID
JOIN Hastalar H ON R.HastaID = H.HastaID
WHERE F.OdemeDurumu = 'Bekliyor';

-- V3: Aylık Gelir Raporu
-- Yönetimin bölüm ve doktor bazında kazancı gördüğü ekran.
CREATE VIEW vw_AylikGelir AS
SELECT 
    B.BolumAdi, 
    D.AdSoyad AS Doktor, 
    MONTH(F.FaturaTarihi) AS Ay, 
    SUM(F.ToplamTutar) AS ToplamGelir
FROM Faturalar F
JOIN Muayeneler M ON F.MuayeneID = M.MuayeneID
JOIN Randevular R ON M.RandevuID = R.RandevuID
JOIN Doktorlar D ON R.DoktorID = D.DoktorID
JOIN Bolumler B ON D.BolumID = B.BolumID
GROUP BY B.BolumAdi, D.AdSoyad, MONTH(F.FaturaTarihi);

-- V4: Hasta Muayene Özeti
-- Hastanın kliniği ne sıklıkla kullandığını gösteren analiz raporu.
CREATE VIEW vw_HastaMuayeneOzeti AS
SELECT 
    H.AdSoyad,
    COUNT(M.MuayeneID) AS ToplamMuayene,
    MAX(M.MuayeneTarihi) AS SonMuayeneTarihi,
    (SELECT B.BolumAdi 
     FROM Randevular R2 
     JOIN Doktorlar D ON R2.DoktorID = D.DoktorID 
     JOIN Bolumler B ON D.BolumID = B.BolumID
     WHERE R2.HastaID = H.HastaID 
     GROUP BY B.BolumID 
     ORDER BY COUNT(*) DESC LIMIT 1) AS EnSikGidilenBolum
FROM Hastalar H
LEFT JOIN Randevular R ON H.HastaID = R.HastaID
LEFT JOIN Muayeneler M ON R.RandevuID = M.RandevuID
GROUP BY H.HastaID, H.AdSoyad;

-- V5: Doktor Müsaitlik (Doluluk) Durumu
-- Doktorların bugün hangi saatlerde dolu olduğunu gösterir.
CREATE VIEW vw_DoktorMusaitlik AS
SELECT 
    D.AdSoyad AS Doktor,
    R.RandevuTarihi,
    R.RandevuSaati,
    'DOLU' AS Durum
FROM Doktorlar D
JOIN Randevular R ON D.DoktorID = R.DoktorID
WHERE R.Durum != 'İptal' AND R.RandevuTarihi >= CURDATE();



