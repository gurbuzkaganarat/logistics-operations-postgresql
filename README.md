# Lojistik operasyonları veritabanı

PostgreSQL üzerinde çalışan, 15 tablolu ve örnek verili bir lojistik operasyon çekirdeği. Müşteri siparişinden depo stok çıkışına, bir siparişin birden fazla sevkiyata bölünmesinden takip olayları ve iade talebine kadar kayıtların nasıl tutarlı tutulacağını gösterir. Portföy çalışmasıdır; tüm kişi, adres ve işlem verileri sentetiktir.

## İş problemi

Bir işletme sipariş, ürün fiyatı, depo stoku ve kargo takibini ayrı dosyalarda tuttuğunda geçmiş satış tutarı değişebilir, aynı ürün stoktan iki kez çıkarılabilir ve bir siparişin hangi pakette gönderildiği kaybolabilir. Bu proje bu kayıtları ilişkisel anahtarlar, kısıtlar ve transaction içindeki operasyonlarla bağlar.

## Kapsam

| Akış | Model ve kural |
| --- | --- |
| Sipariş | Müşteri, sipariş, sipariş satırı ve teslimat adresi |
| Fiyat | Tarihli katalog fiyatı; sipariş satırında gerçekleşen satış fiyatı |
| Depo | Depolar, değiştirilemeyen fiziksel stok hareketleri, anlık bakiye ve ayrılmış stok |
| Stok planı | Depo ve ürün bazında yeniden sipariş eşiği ve hedef stok |
| Sevkiyat | Bir sipariş için birden fazla sevkiyat, sevkiyat kalemleri ve paketler |
| Takip | Kargo firması, takip kodu, sıralı olaylar ve durum geçişleri |
| İade | Teslim edilmiş sevkiyat için miktarı sınırlandırılmış iade talebi |

Bir sipariş farklı depolardan ve kargolarla parça parça gönderilebilir. `allocate_shipment_item` aynı sipariş kaleminin toplam sevk miktarını sınırlar ve eldeki stoktan miktar ayırır. İlk takip olayı kargonun gönderildiğini gösterdiğinde fiziksel stok çıkışı aynı transaction içinde yapılır. Gönderilmeden iptal edilen sevkiyat ayrılmış stoğu serbest bırakır.

## Veri ilişkileri

```mermaid
erDiagram
    CUSTOMERS ||--o{ ORDERS : places
    ORDERS ||--|{ ORDER_ITEMS : contains
    PRODUCTS ||--o{ ORDER_ITEMS : sold_as
    PRODUCTS ||--o{ PRODUCT_PRICES : priced_by
    WAREHOUSES ||--o{ STOCK_MOVEMENTS : records
    PRODUCTS ||--o{ STOCK_MOVEMENTS : moves
    ORDERS ||--o{ SHIPMENTS : fulfilled_by
    WAREHOUSES ||--o{ SHIPMENTS : dispatches
    CARRIERS ||--o{ SHIPMENTS : carries
    SHIPMENTS ||--|{ SHIPMENT_ITEMS : includes
    ORDER_ITEMS ||--o{ SHIPMENT_ITEMS : allocated_to
    SHIPMENTS ||--o{ PACKAGES : packed_as
    SHIPMENTS ||--o{ TRACKING_EVENTS : tracked_by
    SHIPMENT_ITEMS ||--o{ RETURNS : returned_from
```

Şemadaki temel iş kuralları `sql/001_schema.sql` içindedir. İlişki çizimindeki `|{` işaretleri operasyonel niyeti gösterir; bir sipariş oluşturulduğu anda satır ekleme zorunluluğu ve sevkiyat oluşturulduğu anda kalem ekleme zorunluluğu veritabanı tarafından tüm aşamalarda dayatılmaz.

### Alanları gösteren tablo görselleri

Görseller `sql/001_schema.sql` içindeki 15 tablonun alanlarıyla karşılaştırılarak üretilir. `PK` birincil anahtar, `FK` yabancı anahtar, `UQ` benzersiz alan demektir.

![Müşteri, sipariş, ürün ve fiyat tabloları](docs/images/01-orders-and-pricing.png)

![Depo, stok ve sevkiyat tabloları](docs/images/02-inventory-and-shipments.png)

![Kargo takibi, paket ve iade tabloları](docs/images/03-tracking-and-returns.png)

Görselleri şema değişince yeniden üretmek için önce `python -m pip install -r requirements-diagrams.txt`, ardından `python scripts/generate_schema_images.py` çalıştırın. Betik tablo veya alan farkı bulursa görsel üretimini durdurur. Bu ek Python bağımlılığı veritabanını kurmak veya test etmek için gerekmez.

## İndirme ve çalıştırma

GitHub'da bu deponun **Code → Download ZIP** seçeneğiyle dosyaları indirip arşivi açın. Git kullanıyorsanız deponun **Code** bölümündeki HTTPS adresini kopyalayıp `git clone <deponun-HTTPS-adresi>` komutuyla indirin. Komutları açılan proje klasöründe çalıştırın.

Gereksinim: PostgreSQL 16 veya üzeri ve `psql`. Boş bir veritabanı oluşturup bu klasörün kökünde sırayla çalıştırın:

```sh
createdb logistics
psql -v ON_ERROR_STOP=1 -d logistics -f sql/001_schema.sql
psql -v ON_ERROR_STOP=1 -d logistics -f sql/002_operations.sql
psql -v ON_ERROR_STOP=1 -d logistics -f sql/003_seed.sql
psql -v ON_ERROR_STOP=1 -d logistics -f sql/003_scenarios.sql
psql -v ON_ERROR_STOP=1 -d logistics -f sql/004_reports.sql
psql -v ON_ERROR_STOP=1 -d logistics -f demo.sql
psql -v ON_ERROR_STOP=1 -d logistics -f queries.sql
psql -v ON_ERROR_STOP=1 -d logistics -f tests/001_checks.sql
```

`001_schema.sql`, `003_seed.sql` ve `003_scenarios.sql` temiz bir veritabanında bir kez çalıştırılmak içindir. İki sentetik veri dosyası toplam 5 müşteri, 6 ürün, 9 sipariş, 9 sevkiyat, 10 paket ve 2 iade talebi içerir. Tüm veri ve senaryo listesi [test verileri açıklamasında](data/README.md).

`demo.sql` bir siparişin kalemlerini, iki depodan çıkan sevkiyatlarını, stok hareketlerini, teslimat denemelerini ve iadeyi adım adım gösterir. `queries.sql` beş iş raporunu çalıştırır.

pgAdmin ile adım adım denemek için [`notes/02-yerel-demo.md`](notes/02-yerel-demo.md) rehberini kullanın.

Windows'ta PostgreSQL 18 kuruluysa `./scripts/start-pgadmin-demo.ps1` ayrı bir yerel demo sunucusu ve veritabanı hazırlar. Bağlantı: `127.0.0.1:55443`, kullanıcı `portfolio`, veritabanı `portfolio_logistics_demo`. Demo sunucusu yalnızca yerel bağlantı kabul eder ve sentetik veri kullanır. İnceleme sonunda `./scripts/stop-pgadmin-demo.ps1` ile kapatılabilir. Diğer PostgreSQL kurulumları için betiğe `-PgBin` parametresiyle `bin` klasörünü verin.

## Nasıl doğrulanır?

`tests/001_checks.sql` aylık tutarları, sentetik veri sayılarını, stok bakiyesini, parçalı sevkiyatı, teslimat durumlarını, kampanyalı fiyatı, iadeyi ve beş iş raporunu kontrol eder. Ayrıca fazla sevk, negatif/ayrılmış stok tüketimi ve fazla iade denemelerinin reddedildiğini sınar. Sonuçta `All logistics checks passed` görünmelidir. Dosyalar yerel PostgreSQL 18 üzerinde çalıştırıldı ve kontroller geçti. GitHub'a proje kökü olarak yüklendiğinde `.github/workflows/sql.yml` aynı denetimleri PostgreSQL 16 üzerinde çalıştırır.

## İş raporları

Raporların SQL tanımları `sql/004_reports.sql`, örnek çağrıları `queries.sql` içindedir.

| Rapor | Ölçü ve örnek sonuç |
| --- | --- |
| Aylık ürün satışı | Sipariş tarihinin İstanbul ayı; gerçekleşen satır fiyatından brüt tutar. Örnek üç ay: 20.000 / 13.500 / 10.000 TL. İadeler düşülmez. |
| Teslimat istisnaları | Taahhüt zamanını aşan açık sevkiyat, mevcut başarısız durum veya geç tamamlanan teslimat. Demo zamanı 8 Aralık 2026; 5 istisna. Canlı kullanımda `CURRENT_TIMESTAMP` verilir. |
| Kritik stok | Depo ve ürün bazında kullanılabilir miktar (`eldeki − ayrılmış`), yeniden sipariş eşiği ve hedefe ulaşmak için önerilen adet. Örnekte 2 kritik stok kaydı. |
| Kargo performansı | Teslim edilen sevkiyatlarda zamanında teslim oranı ve ortalama taşıma süresi; açık sevkiyatlar ayrıca görünür. Örnekte A: %100, B: %0, C: %50 zamanında. Küçük örnekle gerçek performans kıyaslanamaz. |
| Ürün iade oranı | Teslim edilen adede göre reddedilmemiş iade **talebi** adedi. Örnekte `SKU-101`: %2,5 ve `SKU-420`: %25. Fiziksel iade kabul oranı değildir. |

İndeksler yabancı anahtar erişimi ve sık kullanılan tarih sıralaması için şemada tanımlıdır. Küçük sentetik veri sorgu planı veya ölçek performansı hakkında kanıt sağlamaz; gerçek hacimde `EXPLAIN (ANALYZE, BUFFERS)` ile tekrar ölçmek gerekir.

## Tasarım kararları

- Katalog fiyat değişimleri `product_prices` içinde tarihli tutulur. Gerçekleşen satış fiyatı `order_items.unit_price_try` içinde kalır; kampanya ve müşteri anlaşmaları katalog fiyatından farklı olabilir.
- Teslimat adresi sipariş üzerinde saklanır. Müşteri daha sonra taşınsa da geçmiş teslimat kaydı değişmez.
- Stok hareketleri değiştirilemez; düzeltme yeni hareketle yapılır. `inventory_balances.on_hand` fiziksel miktarı, `reserved` ise henüz gönderilmemiş sevkiyatlara ayrılan miktarı tutar. Kritik stok raporu kullanılabilir miktarı esas alır.
- `shipment_items` hem sevkiyata hem sipariş kalemine bağlıdır. Birleşik yabancı anahtarlar yanlış siparişin kaleminin sevkiyata eklenmesini engeller.
- Operasyonlar `allocate_shipment_item`, `cancel_shipment`, `record_tracking_event` ve `request_return` fonksiyonları üzerinden yürütülür. Satır kilitleri eşzamanlı miktar değişikliklerini sıralar.

## Bilinen sınırlar

Bu sürüm veritabanı çekirdeğidir. API, kullanıcı yetkilendirmesi, gerçek kargo firması entegrasyonu, ücretlendirme, rota optimizasyonu, depo rafları ve tedarikçi alımları henüz yoktur. Doğrudan tablo yazma yetkisi olan bir veritabanı kullanıcısı operasyon fonksiyonlarının bazı kurallarını aşabilir; uygulama rolü eklendiğinde yazma izinleri fonksiyonlarla sınırlandırılmalıdır. İade talebi stok bakiyesini artırmaz; fiziksel kabul ayrı bir stok hareketi gerektirir.

Bir sonraki aşama, bu veritabanı çekirdeği için API ve gerçek entegrasyon sınırlarını belirlemektir.

## Dosyalar

| Dosya | İçerik |
| --- | --- |
| `sql/001_schema.sql` | Tablolar, anahtarlar, kısıtlar ve indeksler |
| `sql/002_operations.sql` | Stok, sevkiyat, takip ve iade işlemleri |
| `sql/003_seed.sql` | Sentetik işletme verileri |
| `sql/003_scenarios.sql` | İptal, kampanya, açık/başarısız teslimat ve çok paketli ek sentetik veriler |
| `sql/004_reports.sql` | Beş iş raporunun SQL tanımları |
| `demo.sql` | Siparişten iadeye operasyonel örnek akış |
| `queries.sql` | Beş rapor için örnek sorgular |
| `tests/001_checks.sql` | İş kuralları için SQL denetimleri |
| `data/raw_orders.csv` | İlk normalizasyon çalışmasının ham örnek verisi |
| `data/README.md` | Test verisi envanteri ve beklenen senaryolar |
| `notes/01-normalizasyon.md` | İlk tasarım tartışması ve kararlar |
| `notes/02-yerel-demo.md` | pgAdmin adımları ve gerçek test çıktılarının açıklaması |
| `scripts/start-pgadmin-demo.ps1` | Ayrı yerel demo sunucusu ve veritabanı kurulumu |
| `scripts/stop-pgadmin-demo.ps1` | Demo sunucusunu durdurma |
| `scripts/generate_schema_images.py` | Şemayla doğrulanan tablo görsellerini üretme |
| `requirements-diagrams.txt` | Yalnızca görsel üretimi için Python bağımlılığı |
