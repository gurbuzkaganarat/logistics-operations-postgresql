# Sentetik test verileri

`sql/003_seed.sql` temel akışı, `sql/003_scenarios.sql` ek iş durumlarını yükler. İki dosya da gerçek müşteriden, firmadan veya projeden alınmış veri içermez. Adlar, adresler, kargo şirketleri ve siparişler örnek olarak yazılmıştır; e-posta adresleri `.test` uzantısını kullanır.

## Veri envanteri

| Varlık | Adet | Ne için? |
| --- | ---: | --- |
| Müşteri | 5 | Tekrarlanan ve farklı müşteriler |
| Ürün | 6 | Ürün kataloğu ve farklı fiyatlar |
| Fiyat kaydı | 9 | Tarihli katalog fiyatı değişimleri |
| Depo | 3 | İstanbul, Ankara ve İzmir'den sevkiyat |
| Kargo firması | 3 | Teslimat performansı karşılaştırması |
| Sipariş | 9 | Onaylı ve iptal edilmiş siparişler |
| Sipariş satırı | 11 | Miktar, gerçekleşen fiyat ve kampanya |
| Sevkiyat | 9 | Parçalı, açık, teslim edilmiş ve başarısız gönderiler |
| Paket | 10 | Bir sevkiyatta birden fazla paket |
| Takip olayı | 15 | Gönderim, başarısız deneme, tekrar ve teslimat |
| İade talebi | 2 | İki üründe miktar ve oran kontrolü |

## İncelenecek örnekler

| Kimlik | Senaryo | Beklenen gözlem |
| --- | --- | --- |
| `1001`–`1003` | `SKU-101` fiyat geçmişi | 50 × 400, 30 × 450, 20 × 500 TL; aylar değişse de eski satış tutarı korunur |
| `1004` | Parçalı sipariş | Adaptör ve çanta iki ayrı depodan `5004` ve `5005` sevkiyatlarıyla çıkar |
| `5005` | Stok ayırma | Çanta fiziksel stok `5`, ayrılmış `1`, kullanılabilir `4`; henüz fiziksel çıkış yok |
| `5002` | Teslimat tekrarı | Başarısız denemeden sonra teslim; taahhüde göre `23` saat geç |
| `5006` | Çok paketli sevkiyat | Tek sevkiyatta `PKG-5006-A` ve `PKG-5006-B` |
| `5007` | Açık sevkiyat | `4` kulaklık ayrılmış, henüz gönderilmemiş |
| `5008` | Mevcut teslimat sorunu | Son durum `failed`; teslimat istisnası raporuna girer |
| `1008` | İptal edilmiş sipariş | Aralık brüt satış raporuna girmez |
| `1009` | Kampanyalı fiyat | Katalog `1.200` TL iken gerçekleşen satış fiyatı `1.100` TL |
| `5009` | Geç teslimat ve iade | Geç teslim edilmiş; `7002` numaralı iade talebi vardır |

## Doğrulama

`tests/001_checks.sql` veri sayılarını, Aralık brüt sipariş tutarını (`12.320` TL), iki kritik stok kaydını, beş teslimat istisnasını, kargo performansını ve iade talep oranlarını denetler. Ayrıca fazla sevk, negatif/ayrılmış stokun tüketilmesi ve sevk miktarını aşan iade girişlerini reddeder.

`demo.sql` operasyon akışını; `queries.sql` iş raporlarını pgAdmin Query Tool'da sırayla açıp incelemek için hazırlanmıştır.
