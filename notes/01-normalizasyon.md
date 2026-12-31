# Gün 1: normalizasyon çalışması

> Bu dosya ilk sipariş/kargo modelinin öğrenme izidir. Güncel lojistik operasyon modeli ve çalıştırma adımları için [README](../README.md) ve [`sql/001_schema.sql`](../sql/001_schema.sql) dosyalarına bakın. İlk taslaktaki sipariş başına tek kargo varsayımı güncel modelde kaldırıldı.

`data/raw_orders.csv` dosyasını inceleyip aşağıdaki soruları kendi cümlelerinle yanıtla. Çözümün kısa olabilir; önemli olan tasarım kararını açıklayabilmek.

## 1. İş kuralları

- Bir siparişte kaç ürün olabilir?
- Bir müşteri kaç sipariş verebilir?
- Bir siparişin kaç kargosu olabilir? İlk sürümde yapacağın varsayımı yaz.
- Bir ürünün katalog fiyatı sonradan değişirse eski sipariş toplamı nasıl korunacak?

## 2. Ham tablonun sorunları

- Tekrar eden üç bilgiyi göster.
- Bir güncelleme, ekleme ve silme anomalisi örneği yaz.
- Ham satırları benzersiz yapan alan veya alan birleşimi nedir?

## 3. 3NF tasarımı

Önerdiğin tabloları ve her tablonun anahtarlarını yaz. İstersen Mermaid ER diyagramı kullan.

```text
Tablo adı:
Sütunlar:
Birincil anahtar:
Yabancı anahtarlar:
Neden ayrı tablo:
```

## 4. Karar notu

En az iki tasarım kararını gerekçelendir. İlk sürümde bilerek çözmediğin bir sınırı da yaz.

## Birlikte incelenecek ilk taslak

Bu taslak `data/raw_orders.csv` içindeki alanları ayırır ve fiyat değişim tarihlerini izlemek için ek bir tablo içerir. İlk sürümde bir siparişin bir müşterisi, bir veya daha fazla ürün satırı ve en fazla bir kargosu vardır. Aynı ürün bir siparişte bir kez görünür; tekrar alındığında miktar artırılır. Teslimat adresi sipariş anındaki haliyle saklanır.

### 1. `customers` — müşteri kimliği ve iletişim bilgileri

| Alan | Önerilen tip | Kural |
| --- | --- | --- |
| `customer_id` | `VARCHAR(20)` | Birincil anahtar; CSV'deki `C001` gibi kimlik |
| `customer_name` | `VARCHAR(150)` | Boş olamaz |
| `customer_email` | `VARCHAR(254)` | Boş olamaz; ilk sürümde benzersiz |

Müşterinin birden çok siparişi olabilir. Bu yüzden `order_id` burada tutulmaz.

### 2. `products` — ürün kimliği

| Alan | Önerilen tip | Kural |
| --- | --- | --- |
| `product_sku` | `VARCHAR(30)` | Birincil anahtar; CSV'deki `SKU-101` gibi kod |
| `product_name` | `VARCHAR(150)` | Boş olamaz |

Güncel katalog fiyatı, ayrı fiyat geçmişindeki en son geçerli kayıttan bulunur. CSV'deki `unit_price_try` ise siparişte uygulanan fiyattır.

### 3. `product_prices` — katalog fiyatı geçmişi

| Alan | Önerilen tip | Kural |
| --- | --- | --- |
| `product_sku` | `VARCHAR(30)` | `products.product_sku` yabancı anahtarı; birleşik birincil anahtarın parçası |
| `effective_from` | `DATE` | Fiyatın geçerli olmaya başladığı tarih; birleşik birincil anahtarın parçası |
| `price_try` | `DECIMAL(12,2)` | Katalog fiyatı; sıfırdan küçük olamaz |

Birleşik birincil anahtar (`product_sku`, `effective_from`) bir ürün için aynı günde ikinci fiyat değişimini engeller. Güncel fiyat, bugüne kadar geçerli olmuş en son tarihli satırdır. Aynı gün birden fazla fiyat değişikliği gerekecekse tarih yerine zaman damgası ve daha ayrıntılı sipariş zamanı gerekir.

### 4. `orders` — sipariş ve teslimat adresi

| Alan | Önerilen tip | Kural |
| --- | --- | --- |
| `order_id` | `BIGINT` | Birincil anahtar; CSV'deki `1001` gibi kimlik |
| `ordered_at` | `DATE` | Boş olamaz; CSV yalnızca tarih içeriyor |
| `customer_id` | `VARCHAR(20)` | `customers.customer_id` yabancı anahtarı |
| `shipping_city` | `VARCHAR(100)` | Boş olamaz |
| `shipping_district` | `VARCHAR(100)` | Boş olamaz |
| `shipping_address` | `VARCHAR(300)` | Boş olamaz |

Adres siparişe yazılır; müşteri daha sonra taşınsa bile eski siparişin teslimat adresi korunur. Varsayılan müşteri adresi ilk sürümün kapsamı dışındadır.

### 5. `order_items` — siparişteki ürün satırları

| Alan | Önerilen tip | Kural |
| --- | --- | --- |
| `order_id` | `BIGINT` | `orders.order_id` yabancı anahtarı; birleşik birincil anahtarın parçası |
| `product_sku` | `VARCHAR(30)` | `products.product_sku` yabancı anahtarı; birleşik birincil anahtarın parçası |
| `quantity` | `INTEGER` | Sıfırdan büyük olmalı |
| `unit_price_try` | `DECIMAL(12,2)` | Sipariş anındaki birim fiyat; sıfırdan küçük olamaz |

Birleşik birincil anahtar (`order_id`, `product_sku`) aynı ürünün bir siparişte ikinci satır olarak girilmesini engeller. Sipariş toplamı `quantity * unit_price_try` değerlerinin toplamıyla hesaplanır; fiyat değişse bile geçmiş toplam korunur.

### 6. `shipments` — kargo takibi

| Alan | Önerilen tip | Kural |
| --- | --- | --- |
| `shipment_code` | `VARCHAR(30)` | Birincil anahtar; CSV'deki `KRG-1001` gibi kod |
| `order_id` | `BIGINT` | `orders.order_id` yabancı anahtarı; ilk sürümde benzersiz |
| `carrier` | `VARCHAR(100)` | Boş olamaz |
| `shipment_status` | `VARCHAR(50)` | Boş olamaz; izin verilen durumlar SQL'de sınırlandırılacak |

`order_id` alanının benzersiz olması ilk sürümde sipariş başına en fazla bir kargo kuralını uygular. Kargo henüz oluşturulmamış bir sipariş olabilir.

### Kagan'ın açıklayacağı kararlar

1. `order_id` neden `customers` yerine `orders` tablosunda?
2. Teslimat adresi neden siparişte saklanıyor?
3. `unit_price_try` neden `order_items` içinde ayrıca tutuluyor?
4. `order_items` için birleşik anahtarın avantajı ve sınırı nedir?
5. Sipariş başına tek kargo varsayımı gerçek bir firmada ne zaman yetersiz kalır?

### Kagan'ın ilk değerlendirmesi

- Bir müşteri birden fazla sipariş verebilir. Bu nedenle siparişi müşteriyle `orders.customer_id` üzerinden ilişkilendiririz.
- Müşterinin kayıtlı adresi olabilir; kayıtlı adresi olmayan müşteri de bulunabilir. Siparişin teslimat adresi ise `orders` üzerinde tutulur.
- Ürünü adı ve stok kodu tanımlar. Sipariş satırında hangi ürünün kaç adet ve hangi fiyattan alındığı bulunur.
- Kargoda kargo kodu, ilgili sipariş, taşıyıcı ve durum takip edilir.

### Fiyat değişimi ve aylık satış kararı

Kagan'ın örneği: Ürün bir ay 400 TL'den 50 adet, sonraki ay 450 TL'den 30 adet, daha sonraki ay 500 TL'den 20 adet satılırsa, aylık satış tutarları sırasıyla 20.000 TL, 13.500 TL ve 10.000 TL olur. Üç ayın toplamı 43.500 TL'dir.

- `product_prices` fiyatın ne zaman değiştiğini ve o tarihteki katalog fiyatını gösterir.
- `orders.ordered_at` satışın hangi ayda gerçekleştiğini gösterir.
- `order_items.quantity` ve `order_items.unit_price_try` gerçekleşen satış miktarını ve birim fiyatını korur. Aylık ciro bu iki alanın çarpımının sipariş ayına göre toplamıdır.
- Katalog fiyatı ile uygulanan satış fiyatı kampanya veya özel anlaşma nedeniyle farklı olabilir. Bu nedenle geçmiş ciroyu fiyat geçmişinden yeniden hesaplamayız.

Buradaki 50/30/20 adet müşteri satışları olarak yorumlandı. İşletmenin tedarikçiden yaptığı ürün alımları kastediliyorsa alış ve stok hareketleri için ayrı kayıtlar gerekir.

Bu tablo taslağı üzerinde kararlar netleşince `schema.sql`, sentetik `seed.sql`, iş odaklı `queries.sql` ve kullanılan veritabanı motoruna uygun prosedürler hazırlanacak.
