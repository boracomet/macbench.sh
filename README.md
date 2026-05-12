# MacBench

macOS için terminalden çalışan küçük bir benchmark ve sistem özeti scripti. [Teddysun bench.sh](https://github.com/teddysun/across/blob/master/bench.sh) tarzında renkli çıktı verir; CPU, bellek, disk, ağ gecikmesi / hızı ve diske sıralı yazma (dd) testini gösterir.

**Gereksinimler**

- macOS (Darwin)
- [Homebrew](https://brew.sh) — `speedtest-cli` kurulumu için kullanılır

## Hızlı kullanım (tek satır)

Scripti doğrudan indirip çalıştırmak için:

```bash
curl -Lso- https://raw.githubusercontent.com/boracomet/macbench.sh/main/macbench.sh | bash
```

`curl` bayrakları:

- `-L` — yönlendirmeleri takip et
- `-s` — ilerleme çıktısını gizle (sessiz)
- `-o-` — dosyayı standart çıktıya yaz (pipe ile `bash`’e vermek için)

## Yerel kopya ile çalıştırma

```bash
git clone https://github.com/boracomet/macbench.sh.git
cd macbench.sh
chmod +x macbench.sh
./macbench.sh
```

## İsteğe bağlı ortam değişkeni

Disk I/O testinin her turda yazdığı veri miktarını MB cinsinden sınırlamak için:

```bash
export MACBENCH_IO_MB=128
curl -Lso- https://raw.githubusercontent.com/boracomet/macbench.sh/main/macbench.sh | bash
```

Varsayılan `256` MB × 3 tur (geçici dosya `/tmp` altında).

## Güvenlik notu

`curl … | bash` her zaman uzaktan gelen kodu çalıştırır. Yalnızca güvendiğiniz kaynak ve sabit bir commit/etiket için raw URL kullanmanız önerilir. İsterseniz önce dosyayı indirip inceleyebilirsiniz:

```bash
curl -Ls -o macbench.sh https://raw.githubusercontent.com/boracomet/macbench.sh/main/macbench.sh
less macbench.sh
bash macbench.sh
```

## Proje

- Depo: [github.com/boracomet/macbench.sh](https://github.com/boracomet/macbench.sh)
- Oluşturan: Bora Ata Turkoglu
