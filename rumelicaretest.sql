-- "Doktorun Bölümünü Bulan Prosedür"

USE RumeliCare;
DELIMITER //
CREATE PROCEDURE sp_DoktorBolumBul ( IN p_DoktorID INT)
BEGIN 
SELECT B.BolumAdi
FROM Bolumler B
JOIN Doktorlar D ON B.BolumID = D.BolumID
WHERE D.DoktorID = P_DoktorID;
END//
DELIMITER ;

CALL sp_DoktorBolumBul(2);

-- "Reçete ID'den Muayene Bilgisi Getirme"
SELECT M.MuayeneID, M.Sikayet, M.Teshis
FROM Receteler R
JOIN Muayeneler M ON R.MuayeneID = M.MuayeneID
WHERE R.ReceteID = 1;


-- "5 Nolu Randevunun Tüm Detayları (3'lü JOIN)"
SELECT 
H.TCNo,
H.AdSoyad AS HastaAdi,
D.AdSoyad AS DoktorAdi,
R.RandevuSaati
FROM Randevular R
JOIN Hastalar H ON R.HastaID = H.HastaID
JOIN Doktorlar D ON R.DoktorID = D.DoktorID
WHERE R.RandevuID = 5;

-- "Silinen Reçete İlaçlarını Loglama (Trigger)"
CREATE TABLE ReceteDetayLog (
LogID INT PRIMARY KEY AUTO_INCREMENT,
SilinenReceteID INT,
SilinenIlacID INT,
SilinmeTarihi DATETIME DEFAULT CURRENT_TIMESTAMP 
);

DELIMITER //
CREATE TRIGGER trg_ReceteDetaySilmeLog
AFTER DELETE ON ReceteDetay
FOR EACH ROW 
BEGIN
INSERT INTO ReceteDetayLog (SilinenReceteID, SilinenIlacID)
VALUES (OLD.ReceteID, OLD.IlacID);
END //
DELIMITER ;

-- "İlaç Fiyatını Arttıran Prosedür" 
DELIMITER //
CREATE PROCEDURE sp_FiyatArttir(IN p_IlacID INT, IN p_ArtisMiktari DECIMAL (10,2))
BEGIN 
UPDATE Ilaclar 
SET Fiyat = Fiyat + p_ArtisMiktari
WHERE IlacID = p_IlacID;
END //
DELIMITER ; 

CALL sp_FiyatArttir(5, 50.00);
SELECT * FROM Ilaclar WHERE IlacID = 5;

-- "Bölüm Doktor Sayıları (VIEW)"
CREATE VIEW vw_BolumDoktorSayilari AS
SELECT 
B.BolumAdi,
COUNT(D.DoktorID) AS DoktorSayisi
FROM Bolumler B
LEFT JOIN Doktorlar D ON B.BolumID = D.BolumID
GROUP BY B.BolumAdi;

SELECT * FROM vw_BolumDoktorSayilari; 

-- "Sadece Kardiyoloji Doktor Sayısı"
SELECT * FROM vw_BolumDoktorSayilari 
WHERE BolumAdi = 'Kardiyoloji' ;

-- Doktorların Randevu Sayıları (GROUP BY Mantığı)
SELECT D.AdSoyad, COUNT(R.RandevuID)
FROM Doktorlar D 
LEFT JOIN Randevular R ON D.DoktorID = R.DoktorID
GROUP BY D.AdSoyad;

-- Belirli Bir Doktora Gelen Hastalar 
SELECT H.AdSoyad, R.RandevuTarihi
FROM Hastalar H
JOIN Randevular R ON H.HastaID = R.HastaID
JOIN Doktorlar D ON R.DoktorID = D.DoktorID 
WHERE D.AdSoyad = 'Dr. Mehmet Demir';

-- Doktorun Cirosunu Hesapla (SUM ve 4 Tablo Bağlama)
SELECT SUM(F.ToplamTutar)
FROM Doktorlar D
JOIN Randevular R ON R.DoktorID = D.DoktorID
JOIN Muayeneler M ON M.RandevuID = R.RandevuID
JOIN FATURALAR F ON M.MuayeneID = F.MuayeneID
WHERE D.AdSoyad = 'Dr. Mehmet Demir'; 

-- İptal Edenleri Yakala (Filtreleme ve JOIN)
SELECT H.AdSoyad AS Hasta, D.AdSoyad AS Doktor, R.RandevuTarihi
FROM Randevular R
JOIN Hastalar H ON R.HastaID = H.HastaID
JOIN Doktorlar D ON R.DoktorID = D.DoktorID
WHERE R.Durum = 'İptal';
 
SELECT B.BolumAdi, COUNT(R.RandevuID) AS BasariliİslemSayisi
FROM Bolumler B
JOIN Doktorlar D ON B.BolumID = D.BolumID
JOIN Randevular R ON  D.DoktorID = R.DoktorID
WHERE R.Durum = 'Tamamlandı'
GROUP BY B.BolumAdi;

-- "Fiyat/Durum Güncelleme Prosedürü Yaz"
// DELIMITER 
CREATE PROCEDURE sp_UcretGuncelle(IN p_DoktorID INT, IN p_YeniUcret DECIMAL (10,2)
BEGIN 
UPDATE Doktorlar 
SET MuayeneUcreti = p_YeniUcret
WHERE DoktorID = p_DoktorID;
END //
DELIMITER ;

-- "Silinen Kaydı Yedekleyen Trigger Yaz"
DELIMITER //
CREATE TRIGGER trg_HastaSilmeYedek
AFTER DELETE ON Hastalar
FOR EACH ROW 
BEGIN
INSERT INTO SilinenHastalar (EskiTC, EskiAd, SilinmeTarihi)
VALUES (OLD.TCNo, OLD.AdSoyad, NOW());
END //
DELIMITER ;

-- "Hatalı Girişi Engelleyen Trigger Yaz"
DELIMITER //
CREATE TRIGGER trg_GecmisTarihEngeli
BEFORE INSERT ON Randevular
FOR EACH ROW 
BEGIN 
IF NEW.RandevuTarihi < CURDATE() THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'HATA: Geçmişe randevu veremezsin!';
END IF;
END // 
DELIMITER ;

-- "İstatistik Getiren Prosedür"
DELIMITER // 
CREATE PROCEDURE sp_BolumDoktorSayisi(IN p_BolumAdi VARCHAR(50))
BEGIN 
SELECT COUNT(*) AS DoktorSayisi
FROM Doktorlar D 
JOIN Bolumler B ON D.BolumID = B.BolumID
WHERE B.BolumAdi = p_BolumAdi;
END //
DELIMITER ;

-- "Telefon Numarasını Güncelleyen Prosedür" 
DELIMITER //
CREATE PROCEDURE sp_TelefonGuncelle(IN p_HastaID INT, IN p_YeniTel VARCHAR(15))
BEGIN 
UPDATE Hastalar
SET Telefon = p_YeniTel
WHERE HastaID = p_HastaID;
END //
DELIMITER ;

-- "Maaş Zammını Loglayan Trigger"
CREATE TABLE FiyatLog (
LogID INT PRIMARY KEY AUTO_INCREMENT,
DoktorID INT,
EskiFiyat DECIMAL (10,2),
YeniFiyat DECIMAL (10,2),
DegisimTarihi DATETIME DEFAULT CURRENT_TIMESTAMP 
);
DELIMITER //
CREATE TRIGGER trg_FiyatDeğisimLog
AFTER UPDATE ON Doktorlar
FOR EACH ROW 
BEGIN
IF OLD.MuayeneUcreti != NEW.MuayeneUcreti THEN
INSERT INTO FiyatLog (DoktorID, EskiFiyat, YeniFiyat)
VALUES (OLD.DoktorID , OLD.MuayeneUcreti, NEW,MuayeneUcreti);
END IF;
END // 
DELIMITER ;

-- "Hastanın Kullandığı İlaçları Getiren Sorgu"
SELECT H.AdSoyad, I.IlacAdi
FROM Hastalar H
JOIN Randevular R ON H.HastaID = R.HastaID
JOIN Muayeneler M ON R.RandevuID = M.RandevuID
JOIN Receteler REC ON M.MuayeneID = Rec.MuayeneID
JOIN ReceteDetay RD ON Rec.ReceteID = RD.ReceteID
JOIN ILACLAR I ON RD.IlacID = I.IlacID
WHERE H.HastaID =2;

-- Stored Procedure (GÜNCELLEME)
DELIMITER //
CREATE PROCEDURE sp_DoktorTelGuncelle (IN p_DoktorID INT , IN p_YeniTel VARCHAR (15))
BEGIN
UPDATE Doktorlar
SET Iletisim = p_YeniTel
WHERE DoktorID = p_DoktorID;
END //
DELIMITER ;

-- Trigger (SİLİNENİ YAKALA)
DELIMITER //
CREATE TRIGGER trg_RandevuSilmeLog
AFTER DELETE ON Randevular
FOR EACH ROW 
BEGIN
INSERT INTO IslemLoglari (IslemTipi, Aciklama)
VALUES ('SİLME', CONCAT('Randevu silindi. ID: ', OLD.RandevuID));
END //
DELIMITER ;

-- Engelleyici Trigger (GÜVENLİK)
DELIMITER //
CREATE TRIGGER trg_NegatifFiyatEngel
BEFORE INSERT ON Ilaclar 
FOR EACH ROW
BEGIN 
IF NEW.Fiyat < 0 THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'HATA: İlaç fiyatı negatif olamaz!';
END IF;
END //
DELIMITER ;






