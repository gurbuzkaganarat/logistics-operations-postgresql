# Yerel demo: hangi kayıt neyi gösteriyor?

Bu sayfadaki sonuçlar sentetik verilerle, temiz bir PostgreSQL 18 veritabanında çalıştırılarak kontrol edildi. `demo.sql` operasyon akışını; `queries.sql` beş iş raporunu gösterir.

## pgAdmin'de çalıştırma

1. Proje klasöründe **kendi PowerShell pencereni** aç ve `./scripts/start-pgadmin-demo.ps1` komutunu çalıştır. Betik yalnızca bu proje için `.local_pg` veri klasörünü ve `portfolio_logistics_demo` veritabanını kullanır. Şema, sentetik veri ve raporları ilk çalıştırmada yükleyip SQL denetimlerini yapar.
2. pgAdmin'de `Servers` üzerinde sağ tıkla, **Register → Server** seç. `General` sekmesinde ad olarak `Lojistik Demo` yaz. `Connection` sekmesinde Host `127.0.0.1`, Port `55443`, Maintenance database `postgres`, Username `portfolio` gir. Parola boş. Kaydet.
3. `Servers → Lojistik Demo → Databases → portfolio_logistics_demo` altında Query Tool'u aç.
4. `demo.sql` dosyasını aç. Her `SELECT` bloğunu sırayla çalıştırıp aşağıdaki sonuçlarla karşılaştır.
5. `queries.sql` dosyasındaki beş raporu çalıştır. Son olarak `tests/001_checks.sql` dosyasını çalıştır; sonuç `All logistics checks passed` olmalı.
6. İnceleme bitince `./scripts/stop-pgadmin-demo.ps1` komutuyla demo sunucusunu kapatabilirsin. Veri dosyaları kalır; bir sonraki başlatmada yeniden yüklenmez.

Bağlantı yalnızca `127.0.0.1` adresinde ve sentetik verilerle çalışır. Bu ayrı demo kümesinde parola yerine `trust` kullanılır; gerçek veri yükleme. `.local_pg` ve günlük dosyası Git tarafından yok sayılır. Şema ve örnek veri dosyaları aynı veritabanında ikinci kez çalıştırılmak için yazılmadı.

## Akış 1: sipariş ve parçalı sevkiyat

`orders` tablosunda `1004` numaralı sipariş Ayşe Demir'e ait. `order_items` içindeki iki satır:

| Ürün | Adet | Birim fiyat | Satır tutarı |
| --- | ---: | ---: | ---: |
| USB-C Adaptör (`SKU-205`) | 2 | 320 TL | 640 TL |
| Çanta (`SKU-310`) | 1 | 780 TL | 780 TL |
| **Sipariş toplamı** | | | **1.420 TL** |

Siparişin iki sevkiyatı var: `5004` İstanbul deposundan adaptörleri gönderip teslim etmiş; `5005` Ankara deposundan çanta için oluşturulmuş, henüz gönderilmemiş. Bu yüzden siparişin tamamına tek bir kargo durumu vermek bilgi kaybettirir.

## Akış 2: fiziksel stok ve ayrılan stok

İstanbul deposuna 10 adaptör girdi, 2 adaptör gönderildi: `on_hand = 8`, `reserved = 0`, `available = 8`. Ankara deposuna 5 çanta girdi; sevkiyat `5005` için 1 çanta ayrıldı. Fiziksel çıkış henüz yok: `on_hand = 5`, `reserved = 1`, `available = 4`.

`allocate_shipment_item` miktarı ayırır. İlk gönderim takip olayı `record_tracking_event` ile yazıldığında ayrılan miktar serbest bırakılır ve fiziksel stoktan çıkılır. `cancel_shipment` gönderilmemiş sevkiyatın ayırdığı stoğu geri bırakır. Bu işlemler transaction içinde çalışır.

## Akış 3: teslimat sorunu

Sevkiyat `5002` 13 Ekim'de teslim alındı. 15 Ekim'de alıcı adreste bulunamadı; 16 Ekim'de tekrar dağıtıma çıkıp teslim edildi. Son durum `delivered`, fakat taahhüt edilen 15 Ekim 18:00 yerine 16 Ekim 17:00'de teslim edildiği için **23 saat geç**. Takip olayları geçmişi korur; son durum tek başına gecikmenin nedenini anlatmaz.

## Akış 4: fiyat ve satış raporu

`SKU-101` ürünü üç farklı ayda sırasıyla 400, 450 ve 500 TL birim fiyattan satıldı. `product_prices` fiyat değişim tarihini, `order_items.unit_price_try` ise gerçekleşen sipariş fiyatını tutar.

| Ay | Adet | Brüt sipariş tutarı |
| --- | ---: | ---: |
| Eylül 2026 | 50 | 20.000 TL |
| Ekim 2026 | 30 | 13.500 TL |
| Kasım 2026 | 20 | 10.000 TL |

Bu rapor `ordered_at` tarihine göre **brüt sipariş tutarıdır**. Tahsilat, vergi, kargo bedeli ve iade düşümü bu modelde yoktur; bu yüzden muhasebe cirosu diye adlandırılmamalıdır.

## Akış 5: stok riski, kargo performansı ve iade

- Ankara deposunda çanta için kullanılabilir stok `4`, yeniden sipariş eşiği `5`, hedef stok `12`: önerilen tamamlamaya göre `8` adet ihtiyaç var.
- Kargo A'nın teslim edilmiş 2 gönderisi de zamanında; oran `%100`. Kargo B'nin teslim edilmiş 1 gönderisi geç; oran `%0`. Örnek çok küçük olduğu için firmaların gerçek performansına dair çıkarım yapılmaz.
- `SKU-101` için teslim edilmiş toplam `80` adet içinden `2` adet iade **talep edilmiş**: talep oranı `%2,5`. İade henüz fiziksel kabul edilmediği için stok artmadı.

## Olumsuz durum denetimleri

`tests/001_checks.sql` fazla sevk, stokun kullanılabilir miktarından fazla düşüş ve sevk edilen miktardan fazla iade denemelerini reddedildiği için başarılı sayar. Ayrıca raporların beklenen temel değerlerini denetler.

## Ek test verileri

`sql/003_scenarios.sql` İzmir deposu ve üçüncü kargo firmasını ekler. `1008` numaralı iptal siparişi Aralık satış toplamına girmez; `1009` numaralı siparişte katalog fiyatı 1.200 TL iken gerçek satış fiyatı 1.100 TL'dir. `5006` iki paketli sevkiyat, `5007` henüz gönderilmemiş rezervasyon, `5008` mevcut başarısız teslimat, `5009` geç teslimat ve iade talebidir. Bu verilerle Aralık brüt sipariş toplamı **12.320 TL**, 8 Aralık demo anındaki teslimat istisnası sayısı **5** olur. Tam liste için [`data/README.md`](../data/README.md) dosyasına bakın.
